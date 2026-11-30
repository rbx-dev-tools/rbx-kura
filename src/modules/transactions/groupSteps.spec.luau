local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransactionTypes = require("./TransactionTypes")
local groupSteps = require("./groupSteps")

local function recordOf(id: TransactionTypes.Id): string
    return if type(id) == "number" then `player/u{id}` else `world/w{id}`
end

return function(spec: SpecTypes.Spec)
    spec.test("steps are grouped by record, participants sorted, steps in the order given", function(expect)
        local steps: { TransactionTypes.Step } = {
            { id = 1002, operation = { name = "Coins.give" }, args = 5 },
            { id = "chest", operation = { name = "Chest.take" }, args = "sword" },
            { id = 1001, operation = { name = "Coins.receive" }, args = 5 },
            { id = 1002, operation = { name = "Bag.receive" }, args = "sword" },
        }
        local grouped = groupSteps(recordOf, steps)
        expect.equal(grouped.participants, { "player/u1001", "player/u1002", "world/wchest" })
        local expected: { [string]: { TransactionTypes.NamedStep } } = {
            ["player/u1001"] = { { operation = "Coins.receive", args = 5 } },
            ["player/u1002"] = { { operation = "Coins.give", args = 5 }, { operation = "Bag.receive", args = "sword" } },
            ["world/wchest"] = { { operation = "Chest.take", args = "sword" } },
        }
        expect.equal(grouped.steps, expected)
    end)

    spec.test("no step, no participant", function(expect)
        expect.equal(groupSteps(recordOf, {}).participants, {})
    end)
end
