-- Injected failures and the latency of the data stores.
--
-- A rule hits the calls that match all the fields it sets: `error` fails the call before anything
-- is written, `committedError` lets the write commit and then fails the call (the caller cannot
-- tell the two apart), `delay` holds the call for extra seconds.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")

local function createFaults(
    random: SimTypes.Prng,
    latencyRandom: SimTypes.Prng,
    onHit: ((
        kind: DataStoreTypes.FaultKind,
        op: string,
        server: string,
        store: string,
        key: string
    ) -> ())?
): DataStoreTypes.Faults
    local rules: { DataStoreTypes.FaultRule } = {}
    local faults = {
        latency = { min = DataStoreFormat.LATENCY.min, max = DataStoreFormat.LATENCY.max },
    }

    local function drop(rule: DataStoreTypes.FaultRule)
        local index = table.find(rules, rule)
        if index then
            table.remove(rules, index)
        end
    end

    local function add(rule: DataStoreTypes.FaultRule): () -> ()
        table.insert(rules, rule)
        return function()
            drop(rule)
        end
    end

    local function match(
        kind: DataStoreTypes.FaultKind,
        op: string,
        server: string,
        store: string,
        key: string
    ): DataStoreTypes.FaultRule?
        for _, rule in table.clone(rules) do
            local applies = rule.kind == kind
                and (rule.op == nil or rule.op == op)
                and (rule.server == nil or rule.server == server)
                and (rule.store == nil or rule.store == store)
                and (rule.key == nil or rule.key == key)
            if applies and (rule.chance == nil or random.chance(rule.chance)) then
                if rule.count ~= nil then
                    rule.count -= 1
                    if rule.count <= 0 then
                        drop(rule)
                    end
                end
                -- A local, so the check narrows it in both type solvers.
                local report = onHit
                if report ~= nil then
                    report(kind, op, server, store, key)
                end
                return rule
            end
        end
        return nil
    end

    return {
        latency = faults.latency,
        add = add,
        match = match,
        failNext = function(op: string, key: string, when: DataStoreTypes.FailWhen)
            add({ kind = if when == "after" then "committedError" else "error", op = op, key = key, count = 1 })
        end,
        sampleLatency = function(): number
            return latencyRandom.range(faults.latency.min, faults.latency.max)
        end,
    }
end

return createFaults
