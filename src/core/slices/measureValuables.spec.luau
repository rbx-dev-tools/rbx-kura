-- What the valuables of a slice give for one value (design 35.4): the amounts, the ids held by each
-- set (those set to true), and a raise when a kind changes or one id is held under two names.
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local measureValuables = require("./measureValuables")

type Bag = { gold: number, swords: { [string]: boolean }, shields: { [string]: boolean } }

local function entryOf(valuables: { [string]: SliceTypes.Valuable }): SliceTypes.Entry
    -- Only `key` and `valuables` are read: the rest of an entry is never touched here.
    local partial: { [string]: unknown } = { key = "bag", valuables = valuables }
    return (partial :: unknown) :: SliceTypes.Entry
end

local function field(name: string): (data: unknown) -> unknown
    return function(data: unknown): unknown
        return (data :: { [string]: unknown })[name] -- the shape each case gives
    end
end

return function(spec: SpecTypes.Spec)
    local entry = entryOf({
        gold = { kind = "amount", measure = field("gold") },
        swords = { kind = "unique", measure = field("swords") },
        shields = { kind = "unique", measure = field("shields") },
    })

    spec.test("amounts by name and the ids each set holds", function(expect)
        local bag: Bag = { gold = 7, swords = { ["s-1"] = true, ["s-2"] = false }, shields = {} }
        expect.equal(
            measureValuables(entry, bag),
            { amounts = { gold = 7 }, uniques = { swords = { ["s-1"] = true }, shields = {} } }
        )
    end)

    spec.test("a kind that changes raises, and so does an id under two names", function(expect)
        local changed = expect.fails(function()
            measureValuables(entry, { gold = {}, swords = {}, shields = {} })
        end)
        expect.truthy(string.find(changed, 'the valuable "gold" of slice "bag" gave a set of ids', 1, true), changed)
        local text = expect.fails(function()
            measureValuables(entry, { gold = 1, swords = "s-1", shields = {} })
        end)
        expect.truthy(string.find(text, "neither kind (a string)", 1, true), text)
        local twice = expect.fails(function()
            measureValuables(entry, { gold = 1, swords = { ["s-1"] = true }, shields = { ["s-1"] = true } })
        end)
        expect.truthy(string.find(twice, 'the unique item "s-1" is held twice in slice "bag"', 1, true), twice)
    end)
end
