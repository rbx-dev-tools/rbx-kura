-- The audit module on manual time, for its specs: an instance of the core whose `applied` signal
-- the spec fires, and a sink whose answers the spec decides. The instance loads no record: the
-- audit only listens, so what it is told is what the core tells of an applied operation.
local AuditTypes = require("./AuditTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local createAudit = require("./createAudit")
local createManualPorts = require("../createManualPorts")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../../core/store/createPlayerData")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local watchPlugins = require("../../testing/watchPlugins")

-- How the sink answers: at once, after `seconds`, by raising, or never.
export type Mode = "ok" | "slow" | "raise" | "hang"

export type Bench = {
    ports: createManualPorts.ManualPorts,
    audit: AuditTypes.Audit,
    plugin: PlayerDataTypes.Plugin,
    -- The batches the sink received, landed or not, and those it answered for.
    received: { AuditTypes.Batch },
    landed: { AuditTypes.Batch },
    sink: (mode: Mode, seconds: number?) -> (),
    -- Applies an operation, as the core's `applied` signal tells it.
    apply: (id: number, coins: number) -> (),
    listening: () -> boolean,
}

local function createAuditBench(config: AuditTypes.Config?): Bench
    local ports = createManualPorts()
    local received: { AuditTypes.Batch } = {}
    local landed: { AuditTypes.Batch } = {}
    local mode: Mode, latency = "ok", 0
    local balances: { [number]: number } = {}
    local listeners = 0

    local made = createPlayerData(createMemoryWorld().server("job"), {
        game = "mygame",
        dataVersion = 1,
        environment = "test",
    })
    local playerData, plugins = watchPlugins(made)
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
    playerData.signals = signals

    local audit = createAudit(playerData, {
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
            elseif how == "slow" then
                ports.tasks.wait(seconds)
            elseif how == "ok" then
                -- The collector answers at once.
            else
                exhaustiveMatch(how)
            end
            table.insert(landed, batch)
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
                category = "Gameplay",
                slice = "coins",
                deltas = { coins = coins },
                uniquesIn = {},
                uniquesOut = {},
                record = made.host.recordOf(id),
                session = "job#1",
                balances = { coins = balances[id] },
            })
        end,
        listening = function(): boolean
            return listeners > 0
        end,
    }
end

return createAuditBench
