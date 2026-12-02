local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local mergeOrders = require("./mergeOrders")

local function save(memory: { [string]: unknown }): PlayerDataTypes.SaveContext
    return {
        session = { id = 1234567890, sessionId = "job#1", record = "player/u1234567890" },
        revision = 3,
        releases = false,
        memory = memory,
        written = false,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("an order leaves the zone only in the write that counts it done", function(expect)
        local stored = { t1 = { kind = "lift", by = "s", seq = 1 }, t2 = { kind = "lift", by = "s", seq = 2 } }
        local context = save({ ordersDone = { t1 = 1 } })
        expect.equal(mergeOrders("orders", stored, nil, context), { t2 = { kind = "lift", by = "s", seq = 2 } })
        expect.equal(mergeOrders("orders", stored, {}, save({})), stored, "never taken from memory")
        expect.equal(mergeOrders("orders", { t1 = 1 }, nil, context), nil, "an empty zone is removed")
    end)

    spec.test("the ids done are the union of the key and memory, the most recent kept", function(expect)
        expect.equal(mergeOrders("ordersDone", { a = 1, b = 2 }, { b = 2, c = 3 }, save({})), { a = 1, b = 2, c = 3 })
        expect.equal(mergeOrders("ordersDone", nil, nil, save({})), nil)
    end)

    spec.test("the owner zones are memory's", function(expect)
        local hold = { order = "h1", by = "support" }
        expect.equal(mergeOrders("hold", nil, hold, save({})), hold)
        expect.equal(mergeOrders("hold", hold, nil, save({})), nil, "a lift removes it")
        expect.equal(mergeOrders("ordersRefused", { x = 1 }, {}, save({})), nil)
    end)
end
