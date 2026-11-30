-- The freeze that makes a change in place raise (deepFreeze); it stops at frozen subtables.
local SpecTypes = require("../../bench/spec/SpecTypes")
local deepFreeze = require("./deepFreeze")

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
end
