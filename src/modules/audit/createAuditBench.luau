-- The audit module on manual time, for its specs: a core that tells of applied operations, and
-- a sink whose answers the spec decides.
local AuditTypes = require("./AuditTypes")
local PluginTypes = require("../PluginTypes")
local createAudit = require("./createAudit")
local createManualPorts = require("../createManualPorts")

-- How the sink answers: at once, after `seconds`, by raising, or never.
export type Mode = "ok" | "slow" | "raise" | "hang"

export type Bench = {
    ports: createManualPorts.ManualPorts,
    audit: AuditTypes.Audit,
    plugin: PluginTypes.Plugin,
    -- The batches the sink received, landed or not, and those it answered for.
    received: { AuditTypes.Batch },
    landed: { AuditTypes.Batch },
    sink: (mode: Mode, seconds: number?) -> (),
    -- Applies an operation, as the core's `applied` signal tells it.
    apply: (id: PluginTypes.Id, coins: number) -> (),
    listening: () -> boolean,
    breakRecords: (broken: boolean) -> (),
}

local function createAuditBench(config: AuditTypes.Config?): Bench
    local ports = createManualPorts()
    local received: { AuditTypes.Batch } = {}
    local landed: { AuditTypes.Batch } = {}
    local mode: Mode, latency = "ok", 0
    local plugins: { PluginTypes.Plugin } = {}
    local listeners: { (applied: AuditTypes.Applied) -> () } = {}
    local balances: { [PluginTypes.Id]: number } = {}
    local broken = false

    local audit = createAudit({
        plug = function(plugin: PluginTypes.Plugin)
            table.insert(plugins, plugin)
        end,
        onApplied = function(listener: (applied: AuditTypes.Applied) -> ()): AuditTypes.Cleanup
            table.insert(listeners, listener)
            return function()
                table.remove(listeners, table.find(listeners, listener))
            end
        end,
        recordOf = function(id: PluginTypes.Id): string
            if broken then
                error("no record for this id")
            end
            return `mygame.player.test.v1/u{id}`
        end,
        sessionOf = function(_id: PluginTypes.Id): string?
            return "job#1"
        end,
        balancesOf = function(id: PluginTypes.Id, _slice: string): { [string]: number }?
            return { coins = balances[id] or 0 }
        end,
    }, {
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
            local how, seconds = mode, latency
            if how == "raise" then
                error("the collector answered 503")
            elseif how == "hang" then
                coroutine.yield()
            elseif how == "slow" then
                ports.tasks.wait(seconds)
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
        apply = function(id: PluginTypes.Id, coins: number)
            balances[id] = (balances[id] or 0) + coins
            for _, listener in table.clone(listeners) do
                listener({
                    id = id,
                    operation = if coins > 0 then "Coins.earn" else "Coins.spend",
                    category = "Gameplay",
                    slice = "coins",
                    deltas = { coins = coins },
                    uniquesIn = {},
                    uniquesOut = {},
                })
            end
        end,
        listening = function(): boolean
            return #listeners > 0
        end,
        breakRecords = function(value: boolean)
            broken = value
        end,
    }
end

return createAuditBench
