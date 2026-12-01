-- The public `noYield` (the owner's helper, requirement A12): the values of a function that ends,
-- the error of one that raises, and for one that yields an error that says so, with the stack of
-- the place it yielded, the rest of the function never running.
local SpecTypes = require("../../bench/spec/SpecTypes")
local noYield = require("./noYield")

local function waitsForTheShop(): boolean
    coroutine.yield()
    return true
end

return function(spec: SpecTypes.Spec)
    spec.test("a function that ends gives every value it returned", function(expect)
        local coins, label = noYield(function(amount: number): (number, string)
            return amount * 2, "coins"
        end, 21)
        expect.equal(coins, 42)
        expect.equal(label, "coins")
    end)

    spec.test("a function that yields raises with its stack, and its rest never runs", function(expect)
        local granted = false
        local problem = expect.fails(function()
            noYield(function()
                waitsForTheShop()
                granted = true
            end)
        end)
        expect.truthy(string.find(problem, "Yielding is not allowed", 1, true) == 1, problem)
        expect.truthy(string.find(problem, "waitsForTheShop", 1, true) ~= nil, problem)
        expect.equal(granted, false)
    end)

    spec.test("a function that raises raises again with its stack", function(expect)
        local problem = expect.fails(function()
            noYield(function()
                error("no such product", 0)
            end)
        end)
        expect.truthy(string.find(problem, "no such product", 1, true) == 1, problem)
    end)
end
