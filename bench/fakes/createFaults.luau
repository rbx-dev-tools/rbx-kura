-- Injected failures and the latency of the data stores.
--
-- A rule hits the calls that match all the fields it sets: `error` fails the call before anything
-- is written, `committedError` lets the write commit and then fails the call, `lateCommit` fails
-- the call while its write is still on its way and lets it land later (the caller cannot tell the
-- three apart), `delay` holds the call for extra seconds, `rerunTransform` runs an UpdateAsync
-- transform once more on the same value before the run that counts (`DataStoreTypes.FaultKind`).
--
-- A rule draws from the stream of the faults only when it matches a call, and the lateness of a
-- `lateCommit` only when one hits: a run with no rule of a kind draws exactly what it drew before
-- that kind existed.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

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
        lateness = { min = DataStoreFormat.LATENESS.min, max = DataStoreFormat.LATENESS.max },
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
        lateness = faults.lateness,
        add = add,
        match = match,
        failNext = function(op: string, key: string, when: DataStoreTypes.FailWhen)
            local kind: DataStoreTypes.FaultKind
            if when == "before" then
                kind = "error"
            elseif when == "after" then
                kind = "committedError"
            elseif when == "late" then
                kind = "lateCommit"
            else
                kind = exhaustiveMatch(when)
            end
            add({ kind = kind, op = op, key = key, count = 1 })
        end,
        sampleLatency = function(): number
            return latencyRandom.range(faults.latency.min, faults.latency.max)
        end,
        sampleLateness = function(): number
            return random.range(faults.lateness.min, faults.lateness.max)
        end,
    }
end

return createFaults
