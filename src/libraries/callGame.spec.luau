-- callGame (requirement A12, design 20.3): a function that returns gives every value it returned,
-- one that raises keeps its stack, one that yields is found at once, named by its stack, and its
-- thread is closed, so the rest of it never runs, whoever resumes the thread later.
local SpecTypes = require("../../bench/spec/SpecTypes")
local callGame = require("./callGame")

local function yieldsInTheMiddle(amount: number): number
    coroutine.yield()
    return amount * 2
end

local function raisesDeep(amount: number): number
    error(`refused {amount}`, 0)
end

return function(spec: SpecTypes.Spec)
    spec.test("a function that returns gives every value, with or without the check", function(expect)
        for _, detect in { true, false } do
            local failure, sum, label = callGame(detect, function(amount: number): (number, string)
                return amount + 1, "sum"
            end, 41)
            expect.equal(failure, nil)
            expect.equal(sum, 42)
            expect.equal(label, "sum")
        end
    end)

    spec.test("a function that returns nothing gives nil when it ends", function(expect)
        expect.equal(callGame(true, function() end), nil)
    end)

    spec.test("a function that raises is Raised, with the stack of the place it raised", function(expect)
        local failure = callGame(true, raisesDeep, 7)
        expect.truthy(failure ~= nil)
        if failure ~= nil then
            expect.equal(failure.kind, "Raised")
            expect.equal(failure.message, "refused 7")
            expect.truthy(string.find(failure.traceback, "raisesDeep", 1, true) ~= nil, failure.traceback)
        end
    end)

    spec.test("a function that yields is Yielded, named by its stack, and its thread is closed", function(expect)
        local finished = false
        local thread: thread? = nil
        local failure = callGame(true, function(amount: number): number
            thread = coroutine.running()
            local doubled = yieldsInTheMiddle(amount)
            finished = true
            return doubled
        end, 5)
        expect.truthy(failure ~= nil)
        if failure ~= nil then
            expect.equal(failure.kind, "Yielded")
            expect.truthy(string.find(failure.traceback, "yieldsInTheMiddle", 1, true) ~= nil, failure.traceback)
        end
        local suspended = thread
        expect.truthy(suspended ~= nil)
        if suspended ~= nil then
            expect.equal(coroutine.status(suspended), "dead", "closed")
            -- What a scheduler does after a `task.wait`: resume the thread. Nothing runs, nothing raises.
            local resumed = coroutine.resume(suspended)
            expect.equal(resumed, false)
        end
        expect.equal(finished, false, "the rest of the function never runs")
    end)

    spec.test("a yield inside a coroutine of the game's own is not a yield of the call", function(expect)
        local failure, sum = callGame(true, function(): number
            local inner = coroutine.create(function()
                coroutine.yield(1)
                coroutine.yield(2)
            end)
            local _, first = coroutine.resume(inner)
            local _, second = coroutine.resume(inner)
            return (tonumber(first) or 0) + (tonumber(second) or 0)
        end)
        expect.equal(failure, nil)
        expect.equal(sum, 3)
    end)
end
