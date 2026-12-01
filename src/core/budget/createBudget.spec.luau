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
        local players = 20
        services.budget = {
            available = function(_: ServiceTypes.RequestType): number
                return 1000000
            end,
            players = function(): number
                return players
            end,
        }
        local budget = createBudget(services, 0.625)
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
        players = 40
        expect.equal(budget.allowance(), 300)
        players = 20
        expect.equal(budget.allowance(), 150)
    end)

    spec.test("a server with few players measures itself against the base of the experience", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        local players, left = 1, 1000000
        services.budget = {
            available = function(_: ServiceTypes.RequestType): number
                return left
            end,
            players = function(): number
                return players
            end,
        }
        local budget = createBudget(services, 0.5)
        expect.equal(budget.allowance(), 150, "half of the base, not half of the 20 one player brings")
        -- The renewals of one player and a dozen saves that cannot wait, in one minute: with an
        -- allowance of 10 the renewals would wait, and nothing is under pressure.
        for _ = 1, 20 do
            budget.spend()
        end
        expect.equal(budget.waitFor("renewal"), 0)
        expect.equal(budget.waitFor("changed"), 0)
        players = 0
        expect.equal(budget.allowance(), 150, "a server with no player too: a task of a tool")
        expect.equal(budget.waitFor("renewal"), 0)
        players = 15
        expect.equal(budget.allowance(), 150)
        players = 16
        expect.equal(budget.allowance(), 160, "past fifteen players, what they bring")

        -- Real pressure still holds a renewal back: a server budget that is low, a throttle code.
        players = 1
        left = 1
        expect.equal(budget.waitFor("renewal"), BudgetFormat.RECHECK_SECONDS)
        left = 1000000
        expect.equal(budget.waitFor("renewal"), 0)
        budget.throttled("experience")
        expect.truthy(budget.waitFor("renewal") >= BudgetFormat.EXPERIENCE_PAUSE_SECONDS)
    end)

    spec.test("a second that leaves the window between two clock readings is not subtracted", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        services.budget = {
            available = function(_: ServiceTypes.RequestType): number
                return 1000000
            end,
            players = function(): number
                return 20
            end,
        }
        -- The clock answers the readings queued first, then `now`: the test decides which reading
        -- of `waitFor` sees a second still in the window and which one sees it gone.
        local queued: { number } = {}
        local now = 0.5
        services.clocks = {
            clock = function(): number
                local reading = table.remove(queued, 1)
                return if reading ~= nil then reading else now
            end,
            time = function(): number
                return now
            end,
        }
        local budget = createBudget(services, 0.625)
        for _ = 1, 100 do
            budget.spend()
        end
        now = 30.5
        for _ = 1, 40 do
            budget.spend()
        end
        -- 140 writes, over the 127.5 of the renewals: `waitFor` reads the clock at 59.9 twice and
        -- sees the second 0 in the window; the next readings are past the minute, which drops it.
        queued = { 59.9, 59.9 }
        now = 60.1
        local wait = budget.waitFor("renewal")
        expect.equal(wait, BudgetFormat.LEAST_WAIT_SECONDS, "the 40 writes left fit: the least wait")
        expect.equal(budget.used(), 40)
    end)

    spec.test("every instance of a server counts against one allowance", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job-a")
        services.budget = {
            available = function(_: ServiceTypes.RequestType): number
                return 1000000
            end,
            players = function(): number
                return 20
            end,
        }
        -- A session instance and an unlocked one (world records), made over the same services.
        local sessions, worlds = createBudget(services, 0.5), createBudget(services, 0.5)
        for _ = 1, 180 do
            sessions.spend()
        end
        expect.equal(worlds.used(), 180, "the writes of the other instance are the server's too")
        expect.truthy(worlds.waitFor("renewal") >= BudgetFormat.LEAST_WAIT_SECONDS, "over 0.85 of 200")
        sessions.throttled("server")
        local other = createBudget(world.server("job-b"), 0.5)
        expect.equal(other.used(), 0, "another server counts its own")
        expect.equal(other.waitFor("renewal"), 0, "and a throttle code here does not hold it")
    end)
end
