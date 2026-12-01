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
        local failure, value = safeCall(outerCaller, 3)
        expect.equal(failure, nil)
        expect.equal(value, 8)
    end)

    spec.test("an error raised three calls deep keeps the stack of the function that raised", function(expect)
        local failure = safeCall(outerCaller, -1)
        expect.truthy(failure ~= nil)
        if failure ~= nil then
            expect.equal(failure.message, "a negative amount")
            local traceback = failure.traceback
            expect.truthy(string.find(traceback, "a negative amount", 1, true) == 1, traceback)
            expect.truthy(string.find(traceback, "deepestRaiser", 1, true) ~= nil, traceback)
            expect.truthy(string.find(traceback, "middleCaller", 1, true) ~= nil, traceback)
            expect.truthy(string.find(traceback, "outerCaller", 1, true) ~= nil, traceback)
        end
    end)

    spec.test("an error that is not a string is turned into its text", function(expect)
        local failure = safeCall(function(): number
            error({ code = 7 })
        end)
        expect.truthy(failure ~= nil)
        if failure ~= nil then
            expect.truthy(string.find(failure.message, "table", 1, true) ~= nil, failure.message)
        end
    end)

    spec.test("every value a function returns comes back, and none after a raise", function(expect)
        local failure, a, b, c = safeCall(function(): (number, string, boolean)
            return 1, "two", true
        end)
        expect.equal(failure, nil)
        expect.equal(a, 1)
        expect.equal(b, "two")
        expect.equal(c, true)
        local raised = table.pack(safeCall(function(): (number, string)
            error("no", 0)
        end))
        expect.truthy(raised[1] ~= nil, "the failure")
        expect.equal(raised[2], nil, "no value after it")
    end)
end
