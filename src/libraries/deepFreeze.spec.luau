-- The freeze that makes a change in place raise (deepFreeze), down to every table, even inside a
-- table the game froze itself; a table frozen whole once is not walked again.
local SpecTypes = require("../../bench/spec/SpecTypes")
local deepFreeze = require("./deepFreeze")
local deepFrozen = require("./deepFrozen")

return function(spec: SpecTypes.Spec)
    spec.test("a frozen value raises on a change in place, down to its subtables", function(expect)
        local value = { coins = 1, bag = { items = { "sword" } } }
        deepFreeze(value)
        expect.truthy(table.isfrozen(value.bag.items), "a nested table is frozen")
        expect.fails(function()
            (value :: any).coins = 2 -- a change in place, on purpose
        end, "a change of a frozen table")
        local fresh = table.clone(value)
        fresh.coins = 2
        deepFreeze(fresh)
        expect.truthy(table.isfrozen(fresh), "the new table is frozen")
        expect.equal(fresh.bag, value.bag, "the subtable is shared, not refrozen")
    end)

    spec.test("a table the game froze itself is walked, and its children frozen", function(expect)
        local inner = { count = 1 }
        local value = { bag = table.freeze({ inner }) }
        deepFreeze(value)
        expect.truthy(table.isfrozen(inner), "the child of a shallow frozen table is frozen")
        expect.equal(deepFrozen[value.bag], true, "known as frozen whole")
    end)

    spec.test("a value that contains itself is frozen once", function(expect)
        local value: { [string]: unknown } = {}
        value.self = value
        deepFreeze(value)
        expect.truthy(table.isfrozen(value))
    end)
end
