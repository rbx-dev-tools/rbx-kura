-- The shape check of an inferred validator (requirement A2): the path of the first mismatch, and
-- the cache of the tables frozen whole that already passed, which an edit does not walk again
-- (design 19.4). On an inventory of 2,000 items, an edit that replaces one item is checked in
-- about 140 us in Lune against 1.2 ms for the whole walk.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local findMismatch = require("./findMismatch")

type Item = { id: string, level: number }

local TEMPLATE = { items = { { id = "", level = 0 } }, gold = 0 }

return function(spec: SpecTypes.Spec)
    spec.test("the path names the first part that differs, and what was expected", function(expect)
        local wrong: { unknown } = { { id = "a", level = 1 }, { id = "b", level = "high" } }
        expect.equal(
            findMismatch({ items = wrong, gold = 1 }, TEMPLATE, {}),
            "items[2].level: a number expected, got a string"
        )
        expect.equal(findMismatch({ items = {} }, TEMPLATE, {}), "gold: a number expected, got nothing")
        expect.equal(findMismatch("bag", TEMPLATE, {}), "a table expected, got a string")
        expect.equal(findMismatch({ items = {}, gold = 1, extra = true }, TEMPLATE, {}), nil)
    end)

    spec.test("a table frozen whole that passed is not walked again; one that is not frozen is", function(expect)
        local passed: { [unknown]: unknown } = {}
        local item: Item = { id = "a", level = 1 }
        local value = { items = { item }, gold = 1 }
        deepFreeze(value)
        expect.equal(findMismatch(value, TEMPLATE, passed), nil)
        expect.equal(passed[item], TEMPLATE.items[1], "the item is known to have the shape of an item")
        expect.equal(passed[value], TEMPLATE)

        local loose = { items = { { id = "b", level = 2 } }, gold = 1 }
        expect.equal(findMismatch(loose, TEMPLATE, passed), nil)
        expect.equal(passed[loose], nil, "a table that can still change is never kept")
    end)
end
