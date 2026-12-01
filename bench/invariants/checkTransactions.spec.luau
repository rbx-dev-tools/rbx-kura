local AdapterTypes = require("../adapters/AdapterTypes")
local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local asTable = require("../../src/libraries/asTable")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local createTemplate = require("../game/createTemplate")

-- The naive adapter, reading a field `tx` of the stored value as a prepared transaction.
local function withPending(): AdapterTypes.Adapter
    local adapter = table.clone(adapterFactories["naive-transact"]())
    local readStored = adapter.readStored
    adapter.readStored = function(value: unknown): AdapterTypes.StoredProfile
        local stored = readStored(value)
        local fields = asTable(value)
        local id = if fields then fields.tx else nil
        stored.pending = if type(id) == "string" then id else nil
        return stored
    end
    return adapter
end

return function(spec: SpecTypes.Spec)
    spec.test("a record left prepared for a transaction at rest breaches T6", function(expect)
        local adapter = withPending()
        local report = checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            local prepared: { [unknown]: unknown } = asTable(createTemplate()) or {}
            prepared.tx = "trade7"
            store:SetAsync(adapter.keyOf(1001), prepared)
            store:SetAsync(adapter.keyOf(1002), createTemplate())
        end)
        expect.equal(countViolations(report, "T6", "left prepared"), 1)
    end)

    spec.test("a record whose transaction was resolved before rest breaches nothing", function(expect)
        local adapter = withPending()
        local report = checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            local prepared: { [unknown]: unknown } = asTable(createTemplate()) or {}
            prepared.tx = "trade7"
            store:SetAsync(adapter.keyOf(1001), prepared)
            store:SetAsync(adapter.keyOf(1001), createTemplate())
        end)
        expect.equal(countViolations(report, "T6"), 0)
    end)

    spec.test("a record the rest pass resolves is counted prepared at rest, and breaches nothing", function(expect)
        local adapter = withPending()
        local report = checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            local prepared: { [unknown]: unknown } = asTable(createTemplate()) or {}
            prepared.tx = "trade7"
            store:SetAsync(adapter.keyOf(1001), prepared)
            world.history.record({ kind = "rest" })
            world.addServer("Rest").getDataStore(adapter.store):SetAsync(adapter.keyOf(1001), createTemplate())
        end)
        expect.equal(countViolations(report, "T6"), 0)
        expect.equal(report.metrics.preparedAtRest, 1, "prepared at rest")
    end)

    spec.test("a decision key left once the rest pass is over breaches T6", function(expect)
        local adapter = withPending()
        adapter.decisions = "decisions"
        local function run(removed: boolean)
            return checkSynthetic(adapter, false, function(world)
                world.addServer("A").getDataStore("decisions"):SetAsync("A.1", { state = "committed" })
                world.history.record({ kind = "rest" })
                if removed then
                    world.addServer("RestTools").getDataStore("decisions"):RemoveAsync("A.1")
                end
            end)
        end
        expect.equal(countViolations(run(false), "T6", "decision key"), 1)
        expect.equal(countViolations(run(true), "T6"), 0)
    end)

    spec.test("a release written still prepared after its own server decided breaches T2", function(expect)
        local adapter = withPending()
        adapter.decisions, adapter.locksInKey = "decisions", true
        local function run(decidedFirst: boolean)
            return checkSynthetic(adapter, false, function(world)
                local server = world.addServer("A")
                local decisions = server.getDataStore("decisions")
                -- Released: the value names no holder.
                local prepared: { [unknown]: unknown } = asTable(createTemplate()) or {}
                prepared.tx = "A.1"
                if decidedFirst then
                    decisions:SetAsync("A.1", { state = "aborted" })
                end
                server.getDataStore(adapter.store):SetAsync(adapter.keyOf(1001), prepared)
                if not decidedFirst then
                    decisions:SetAsync("A.1", { state = "aborted" })
                end
            end)
        end
        expect.equal(countViolations(run(true), "T2", "still prepared"), 1)
        expect.equal(countViolations(run(false), "T2"), 0)
    end)
end
