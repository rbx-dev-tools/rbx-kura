-- The audit module on manual time, for its specs: an instance of the core whose `applied` signal
-- the spec fires, and a sink whose answers the spec decides. The instance loads no record: the
-- audit only listens, so what it is told is what the core tells of an applied operation.
local AuditTypes = require("../../modules/audit/AuditTypes")
local KuraTypes = require("../../src/KuraTypes")
local ModuleBenchTypes = require("./ModuleBenchTypes")
local createManualPorts = require("./createManualPorts")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createStore = require("../../src/core/store/createStore")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")
local hostOf = require("../../src/core/store/hostOf")
local runAudit = require("../../modules/audit/runAudit")
local watchPlugins = require("../../src/testing/watchPlugins")

type Mode = ModuleBenchTypes.AuditBenchMode

type Bench = ModuleBenchTypes.AuditBench

local function createAuditBench(config: AuditTypes.Config?): Bench
    local ports = createManualPorts()
    local received: { AuditTypes.Batch } = {}
    local landed: { AuditTypes.Batch } = {}
    local mode: Mode, latency = "ok", 0
    local balances: { [number]: number } = {}
    local listeners = 0

    local made = createStore({
        services = createMemoryWorld().server("job"),
        storeName = "mygame",
    })
    local store, plugins = watchPlugins(made)
    -- The same signal, counting who listens to it.
    local applied = table.clone(made.signals.applied)
    applied.connect = function(listener: (event: AuditTypes.Applied) -> ()): AuditTypes.Cleanup
        local disconnect = made.signals.applied.connect(listener)
        listeners += 1
        return function()
            listeners -= 1
            disconnect()
        end
    end
    local signals = table.clone(made.signals)
    signals.applied = applied
    store.signals = signals
    -- The end of a session, which the spec announces when it wants (`endSession`).
    local endedListeners: { (session: KuraTypes.Session) -> () } = {}
    hostOf(store).ended = function(listener: (session: KuraTypes.Session) -> ()): KuraTypes.Cleanup
        table.insert(endedListeners, listener)
        return function()
            local at = table.find(endedListeners, listener)
            if at ~= nil then
                table.remove(endedListeners, at)
            end
        end
    end

    local audit = runAudit(store, {
        time = ports.clocks.time,
        spawn = ports.tasks.spawn,
        delay = ports.tasks.delay,
        wait = ports.tasks.wait,
        warn = ports.report.warn,
        count = ports.report.count,
        server = "job",
        build = "318",
    }, {
        send = function(batch: AuditTypes.Batch)
            table.insert(received, batch)
            local how: Mode, seconds = mode, latency
            if how == "raise" then
                error("the collector answered 503")
            elseif how == "hang" then
                coroutine.yield()
                table.insert(landed, batch)
            elseif how == "slow" then
                ports.tasks.wait(seconds)
                table.insert(landed, batch)
            elseif how == "ok" then
                table.insert(landed, batch)
            else
                exhaustiveMatch(how)
            end
        end,
    }, config)

    return {
        ports = ports,
        audit = audit,
        plugin = plugins[1],
        received = received,
        landed = landed,
        sink = function(how: Mode, seconds: number?)
            mode, latency = how, seconds or 0
        end,
        apply = function(id: number, coins: number)
            balances[id] = (balances[id] or 0) + coins
            made.signals.applied.fire({
                id = id,
                operation = if coins > 0 then "Coins.earn" else "Coins.spend",
                slice = "coins",
                deltas = { coins = coins },
                uniquesIn = {},
                uniquesOut = {},
                record = hostOf(made).recordOf(id),
                session = "job#1",
                origin = "game",
                balances = { coins = balances[id] },
                args = coins,
            })
        end,
        listening = function(): boolean
            return listeners > 0
        end,
        endSession = function()
            local session: KuraTypes.Session = { id = 1234567890, sessionId = "job#1", record = "player/u1234567890" }
            for _, listener in table.clone(endedListeners) do
                listener(session)
            end
        end,
    }
end

return createAuditBench
