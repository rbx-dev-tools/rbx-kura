-- The audit module (design 11.5, requirements A4, I2, I5): every operation applied becomes one
-- event, kept in memory and handed to a sink in batches, once a period, when a batch is full and
-- at shutdown.
--
-- It never blocks the game. Adding an event makes no request, never yields and never raises. The
-- sink runs in threads of the module, a few at a time, each with a timeout. Memory is bounded:
-- when the sink stops answering, new events are dropped.
--
-- It detects, it guarantees nothing: a lost batch is not sent again. Every hole is counted. On
-- the collector's side, the batches of a server are numbered and each says how many events were
-- dropped before it. On the server's side, `stats` and the counters of the report.
local AuditFormat = require("./AuditFormat")
local AuditTypes = require("./AuditTypes")
local PluginTypes = require("../PluginTypes")
local buildEvent = require("./buildEvent")

local function createAudit(
    host: AuditTypes.Host,
    ports: AuditTypes.Ports,
    sink: AuditTypes.Sink,
    config: AuditTypes.Config?
): AuditTypes.Audit
    local settings: AuditTypes.Config = config or {}
    local flushSeconds = settings.flushSeconds or AuditFormat.AUDIT_FLUSH_SECONDS
    local batchEvents = settings.batchEvents or AuditFormat.AUDIT_BATCH_EVENTS
    local bufferEvents = settings.bufferEvents or AuditFormat.AUDIT_BUFFER_EVENTS

    local buffer: { AuditTypes.OperationEvent } = {}
    -- Events dropped since the last batch was made.
    local droppedSince = 0
    local sequence = 0
    local inFlight = 0
    local stopped = false
    local fullFlushAsked = false
    local emitted, sent, dropped, lostBatches, lostEvents = 0, 0, 0, 0, 0

    local function drop()
        droppedSince += 1
        dropped += 1
        ports.count(AuditFormat.COUNT_DROPPED, 1)
    end

    local function send(batch: AuditTypes.Batch)
        inFlight += 1
        local settled = false
        local function settle(delivered: boolean)
            if settled then
                return
            end
            settled = true
            inFlight -= 1
            if delivered then
                sent += #batch.events
            else
                lostBatches += 1
                lostEvents += #batch.events
                ports.count(AuditFormat.COUNT_LOST_BATCHES, 1)
                ports.count(AuditFormat.COUNT_LOST_EVENTS, #batch.events)
            end
        end
        local cancel = ports.delay(AuditFormat.AUDIT_SEND_TIMEOUT_SECONDS, function()
            settle(false)
        end)
        ports.spawn(function()
            local ok = pcall(sink.send, batch)
            cancel()
            settle(ok)
        end)
    end

    -- Makes batches of what is waiting and sends them. `least` is the fewest events worth a batch:
    -- none at the period and at shutdown, where a batch may carry nothing but a count of drops,
    -- and a full batch when one filled up between two periods. `all` ignores how many batches the
    -- sink already holds (shutdown).
    local function flush(least: number, all: boolean)
        while
            #buffer >= least
            and (#buffer > 0 or droppedSince > 0)
            and (all or inFlight < AuditFormat.AUDIT_SENDS_IN_FLIGHT)
        do
            local count = math.min(#buffer, batchEvents)
            local events = table.move(buffer, 1, count, 1, {})
            buffer = table.move(buffer, count + 1, #buffer, 1, {})
            sequence += 1
            local batch: AuditTypes.Batch = {
                server = ports.server,
                build = ports.build,
                sequence = sequence,
                dropped = droppedSince,
                events = events,
            }
            droppedSince = 0
            send(batch)
        end
    end

    local function emit(event: AuditTypes.OperationEvent)
        emitted += 1
        if stopped or #buffer >= bufferEvents then
            drop()
            return
        end
        table.insert(buffer, event)
        -- A full batch leaves without waiting for the period, from a thread of its own: the
        -- caller is the game, in the middle of an operation.
        if #buffer >= batchEvents and not fullFlushAsked then
            fullFlushAsked = true
            ports.delay(0, function()
                fullFlushAsked = false
                flush(batchEvents, false)
            end)
        end
    end

    local disconnect = host.onApplied(function(applied: AuditTypes.Applied)
        local ok, event = pcall(function(): AuditTypes.OperationEvent
            return buildEvent(applied, {
                record = host.recordOf(applied.id),
                session = if host.sessionOf ~= nil then host.sessionOf(applied.id) else nil,
                balances = if host.balancesOf ~= nil then host.balancesOf(applied.id, applied.slice) else nil,
                build = ports.build,
                server = ports.server,
                at = ports.time(),
            })
        end)
        if ok then
            emit(event)
        else
            -- What the game gave to describe the record raised: the operation is not audited,
            -- and it is counted. The game itself is never told.
            emitted += 1
            drop()
        end
    end)

    ports.spawn(function()
        while not stopped do
            ports.wait(flushSeconds)
            if not stopped then
                flush(0, false)
            end
        end
    end)

    host.plug({
        name = AuditFormat.PLUGIN_NAME,
        zones = {},
        merge = function(_zone: string, stored: unknown, _memory: unknown, _save: PluginTypes.SaveContext): unknown
            return stored
        end,
        -- The last batches leave before the releases, and get a moment to land. The events of
        -- operations applied after this point are not kept.
        beforeClose = function()
            flush(0, true)
            stopped = true
            local waited = 0
            while inFlight > 0 and waited < AuditFormat.AUDIT_CLOSE_WAIT_SECONDS do
                ports.wait(AuditFormat.AUDIT_CLOSE_POLL_SECONDS)
                waited += AuditFormat.AUDIT_CLOSE_POLL_SECONDS
            end
        end,
    })

    return {
        emit = emit,
        flush = function()
            flush(0, false)
        end,
        stats = function(): AuditTypes.Stats
            return {
                emitted = emitted,
                sent = sent,
                dropped = dropped,
                lostBatches = lostBatches,
                lostEvents = lostEvents,
                waiting = #buffer,
            }
        end,
        stop = function()
            stopped = true
            disconnect()
        end,
    }
end

return createAudit
