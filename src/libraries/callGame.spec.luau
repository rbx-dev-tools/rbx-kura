-- callGame (requirement A12, design 20.3): a function that returns gives its value, one that
-- raises keeps its stack, one that yields is found at once and named by its stack, and what the
-- abandoned thread does later is ignored.
local SpecTypes = require("../../bench/spec/SpecTypes")
local callGame = require("./callGame")
local runGame = require("./runGame")

local function yieldsInTheMiddle(amount: number): number
    coroutine.yield()
    return amount * 2
end

local function raisesDeep(amount: number): number
    error(`refused {amount}`, 0)
end

return function(spec: SpecTypes.Spec)
    spec.test("a function that returns gives its value, with or without the check", function(expect)
        for _, detect in { true, false } do
            local caught = callGame(detect, function(amount: number): number
                return amount + 1
            end, 41)
            expect.equal(caught.ok, true)
            if caught.ok then
                expect.equal(caught.value, 42)
            end
        end
    end)

    spec.test("a function that raises is Raised, with the stack of the place it raised", function(expect)
        local caught = callGame(true, raisesDeep, 7)
        expect.equal(caught.ok, false)
        if not caught.ok then
            expect.equal(caught.failure.kind, "Raised")
            expect.equal(caught.failure.message, "refused 7")
            expect.truthy(string.find(caught.failure.traceback, "raisesDeep", 1, true) ~= nil, caught.failure.traceback)
        end
    end)

    spec.test("a function that yields is Yielded, named by its stack, and its later end is ignored", function(expect)
        local finished = false
        local caught = callGame(true, function(amount: number): number
            local doubled = yieldsInTheMiddle(amount)
            finished = true
            return doubled
        end, 5)
        expect.equal(caught.ok, false)
        if not caught.ok then
            expect.equal(caught.failure.kind, "Yielded")
            local traceback = caught.failure.traceback
            expect.truthy(string.find(traceback, "yieldsInTheMiddle", 1, true) ~= nil, traceback)
        end
        expect.equal(finished, false, "the check does not wait for the thread")
    end)

    spec.test("a yield inside a coroutine of the game's own is not a yield of the call", function(expect)
        local caught = callGame(true, function(): number
            local inner = coroutine.create(function()
                coroutine.yield(1)
                coroutine.yield(2)
            end)
            local _, first = coroutine.resume(inner)
            local _, second = coroutine.resume(inner)
            return (tonumber(first) or 0) + (tonumber(second) or 0)
        end)
        expect.equal(caught.ok, true)
        if caught.ok then
            expect.equal(caught.value, 3)
        end
    end)

    spec.test("runGame says nil for a function that ends, and how one failed", function(expect)
        expect.equal(runGame(true, function() end), nil)
        local raised = runGame(true, function()
            error("broken", 0)
        end)
        expect.equal(if raised ~= nil then raised.kind else nil, "Raised")
        local yielded = runGame(true, function()
            coroutine.yield()
        end)
        expect.equal(if yielded ~= nil then yielded.kind else nil, "Yielded")
    end)
end
