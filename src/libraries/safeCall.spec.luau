local SpecTypes = require("../../bench/spec/SpecTypes")
local safeCall = require("./safeCall")

local function deepestRaiser(amount: number): number
    if amount < 0 then
        error("a negative amount", 0)
    end
    return amount
end

local function middleCaller(amount: number): number
    return deepestRaiser(amount) + 1
end

local function outerCaller(amount: number): number
    return middleCaller(amount) * 2
end

return function(spec: SpecTypes.Spec)
    spec.test("a function that returns gives its value", function(expect)
        local caught = safeCall(outerCaller, 3)
        expect.equal(caught.ok, true)
        if caught.ok then
            expect.equal(caught.value, 8)
        end
    end)

    spec.test("an error raised three calls deep keeps the stack of the function that raised", function(expect)
        local caught = safeCall(outerCaller, -1)
        expect.equal(caught.ok, false)
        if not caught.ok then
            expect.equal(caught.failure.message, "a negative amount")
            local traceback = caught.failure.traceback
            expect.truthy(string.find(traceback, "a negative amount", 1, true) == 1, traceback)
            expect.truthy(string.find(traceback, "deepestRaiser", 1, true) ~= nil, traceback)
            expect.truthy(string.find(traceback, "middleCaller", 1, true) ~= nil, traceback)
            expect.truthy(string.find(traceback, "outerCaller", 1, true) ~= nil, traceback)
        end
    end)

    spec.test("an error that is not a string is turned into its text", function(expect)
        local caught = safeCall(function(): number
            error({ code = 7 })
        end)
        expect.equal(caught.ok, false)
        if not caught.ok then
            expect.truthy(string.find(caught.failure.message, "table", 1, true) ~= nil, caught.failure.message)
        end
    end)
end
