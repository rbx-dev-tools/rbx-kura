-- The sweep counts its writes in the window of the server (requirement E3, review m145, point 4).
local SpecTypes = require("../../bench/spec/SpecTypes")
local countSweepWrites = require("./countSweepWrites")
local createBudget = require("../../src/core/budget/createBudget")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")

return function(spec: SpecTypes.Spec)
    spec.test("each write of the sweep counts once against the window of the server", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local budget = createBudget(services, 0.5)
        local counted = countSweepWrites(services)
        local store = counted.dataStores.get("players")
        store:UpdateAsync("u1234567890", function(): (unknown, { number }?, { [string]: unknown }?)
            return { a = 1 }, nil, nil
        end)
        store:SetAsync("u1234567891", { b = 2 })
        expect.equal(budget.used(), 2, "an UpdateAsync and a SetAsync")
        expect.equal(counted.dataStores.getFresh("players", "u1234567891"), { b = 2 }, "the reads go through")
        expect.equal(budget.used(), 2, "a read is not counted")

        -- Every server of the memory world carries its window, as on Roblox: take it away.
        local bare = table.clone(createMemoryWorld().server("job"))
        bare.writes = nil
        expect.equal(countSweepWrites(bare), bare, "no window: nothing to count in")
    end)
end
