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
end
