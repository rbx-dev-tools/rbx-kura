-- The allowance of the library and its waits (requirement E3, design 23.4), on clocks set by hand.
local BudgetFormat = require("./BudgetFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createBudget = require("./createBudget")
local createMemoryWorld = require("../../testing/createMemoryWorld")

return function(spec: SpecTypes.Spec)
    spec.test("with no budget port nothing waits, except after a throttle code", function(expect)
        local world = createMemoryWorld()
        local budget = createBudget(world.server("job-a"), 0.5)
        for _ = 1, 1000 do
            budget.spend()
        end
        expect.equal(budget.waitFor("renewal"), 0)
        expect.equal(budget.waitFor("changed"), 0)
        budget.throttled("server")
        expect.truthy(budget.waitFor("renewal") >= BudgetFormat.SERVER_PAUSE_SECONDS)
        expect.equal(budget.waitFor("urgent"), 0, "a write that cannot wait never does")
    end)

    spec.test("the allowance is what the players bring, less the reserve, over the last minute", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        local players = 10
        services.budget = {
            available = function(_: ServiceTypes.RequestType): number
                return 1000000
            end,
            players = function(): number
                return players
            end,
        }
        local budget = createBudget(services, 0.25)
        expect.equal(budget.allowance(), 150)
        for _ = 1, 127 do
            expect.equal(budget.waitFor("renewal"), 0)
            budget.spend()
        end
        local wait = budget.waitFor("renewal")
        expect.truthy(wait >= BudgetFormat.LEAST_WAIT_SECONDS, "the renewals stop at their share of the allowance")
        expect.equal(budget.waitFor("changed"), 0, "the rest is for the saves that carry changes")
        for _ = 1, 15 do
            budget.spend()
        end
        expect.truthy(budget.waitFor("changed") >= BudgetFormat.LEAST_WAIT_SECONDS)
        expect.equal(budget.used(), 142)

        -- The writes leave the window a minute after they were sent.
        world.advance(BudgetFormat.WINDOW_SECONDS + 1)
        expect.equal(budget.used(), 0)
        expect.equal(budget.waitFor("renewal"), 0)

        -- Players who leave take their part of the allowance with them.
        players = 0
        expect.truthy(budget.waitFor("changed") >= BudgetFormat.LEAST_WAIT_SECONDS)
    end)
end
