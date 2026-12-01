-- Totals cached per item table (requirement A10, design 19.3): over random edits made as the
-- library makes them (copy, change, restore sharing, freeze), the cached total always equals a
-- full pass, and the cache serves the items that did not change.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local copyWithOrigins = require("../../libraries/copyWithOrigins")
local createPrng = require("../../../bench/sim/createPrng")
local deepFreeze = require("../../libraries/deepFreeze")
local perItem = require("./perItem")
local restoreByOrigin = require("../../libraries/restoreByOrigin")

type Item = { kind: string, count: number }
type Bag = { items: { Item } }

local KINDS = { "material", "tool", "relic" }
local SEEDS = 20
local EDITS = 200

local function fullPass(bag: Bag): number
    local sum = 0
    for _, item in bag.items do
        if item.kind == "material" then
            sum += item.count
        end
    end
    return sum
end

return function(spec: SpecTypes.Spec)
    spec.test("on random edits the cached total equals the full pass", function(expect)
        for seed = 1, SEEDS do
            local prng = createPrng(seed)
            local counted = 0
            local materials = perItem(function(bag: Bag): { Item }
                return bag.items
            end, function(item: Item): number
                counted += 1
                return if item.kind == "material" then item.count else 0
            end)
            local value: Bag = { items = {} }
            for _ = 1, 50 do
                table.insert(value.items, { kind = KINDS[prng.integer(1, 3)], count = prng.integer(1, 9) })
            end
            deepFreeze(value)
            expect.equal(materials(value), fullPass(value), `seed {seed}, first pass`)
            for edit = 1, EDITS do
                local origins: { [unknown]: unknown } = {}
                local copy = copyWithOrigins(value, origins) :: Bag -- a deep copy of a Bag is a Bag
                local roll = prng.integer(1, 5)
                local size = #copy.items
                if roll == 1 or size == 0 then
                    table.insert(copy.items, prng.integer(1, size + 1), { kind = KINDS[prng.integer(1, 3)], count = 1 })
                elseif roll == 2 then
                    table.remove(copy.items, prng.integer(1, size))
                elseif roll == 3 then
                    local a, b = prng.integer(1, size), prng.integer(1, size)
                    copy.items[a], copy.items[b] = copy.items[b], copy.items[a]
                elseif roll == 4 then
                    copy.items[prng.integer(1, size)].count += prng.integer(-2, 5)
                else
                    copy.items[prng.integer(1, size)].kind = KINDS[prng.integer(1, 3)]
                end
                value = restoreByOrigin(copy, origins) :: Bag -- the copy, or the old Bag itself
                deepFreeze(value)
                counted = 0
                local cached = materials(value)
                expect.equal(cached, fullPass(value), `seed {seed}, edit {edit}`)
                expect.truthy(counted <= 2, `seed {seed}, edit {edit}: {counted} items counted, at most the new ones`)
            end
        end
    end)

    spec.test("a table that is not frozen is counted every time", function(expect)
        local counted = 0
        local total = perItem(function(bag: Bag): { Item }
            return bag.items
        end, function(item: Item): number
            counted += 1
            return item.count
        end)
        local loose: Bag = { items = { { kind = "material", count = 2 } } }
        expect.equal(total(loose), 2)
        loose.items[1].count = 5
        expect.equal(total(loose), 5, "a change in place of an unfrozen item is seen")
        expect.equal(counted, 2)
    end)

    spec.test("a list the game froze itself, holding an item that still changes, is counted again", function(expect)
        local total = perItem(function(bag: Bag): { Item }
            return bag.items
        end, function(item: Item): number
            return item.count
        end)
        local item: Item = { kind = "material", count = 2 }
        -- `table.freeze` is shallow: the list is frozen, the item in it is not.
        local shallow: Bag = { items = table.freeze({ item }) }
        expect.equal(total(shallow), 2)
        item.count = 7
        expect.equal(total(shallow), 7, "the sum of a list frozen by the game is not kept")
        deepFreeze(shallow)
        expect.truthy(table.isfrozen(item), "deepFreeze walks into a table the game froze")
        expect.equal(total(shallow), 7)
    end)
end
