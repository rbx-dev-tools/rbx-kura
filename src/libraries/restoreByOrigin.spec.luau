-- The writing mode `copy` (requirement A10, design 19.2): sharing with the old value is restored
-- by origin, so a table that moved or that a removal shifted keeps its identity.
local SpecTypes = require("../../bench/spec/SpecTypes")
local copyWithOrigins = require("./copyWithOrigins")
local deepFreeze = require("./deepFreeze")
local restoreByOrigin = require("./restoreByOrigin")

type Item = { id: string, count: number }
type Bag = { items: { Item }, gold: number }

local function bag(): Bag
    local value: Bag = {
        items = {
            { id = "a", count = 1 },
            { id = "b", count = 2 },
            { id = "c", count = 3 },
            { id = "d", count = 4 },
        },
        gold = 10,
    }
    deepFreeze(value)
    return value
end

-- Runs `change` on a copy that remembers its origins, then restores sharing, as `runWrite` does.
local function write(old: Bag, change: (copy: Bag) -> ()): Bag
    local origins: { [unknown]: unknown } = {}
    local copy = copyWithOrigins(old, origins) :: Bag -- a deep copy of a Bag is a Bag
    change(copy)
    return restoreByOrigin(copy, origins) :: Bag -- the copy, or the old Bag itself
end

return function(spec: SpecTypes.Spec)
    spec.test("a copy left as it was is the old value itself", function(expect)
        local old = bag()
        expect.equal(rawequal(write(old, function(_: Bag) end), old), true)
    end)

    spec.test("a removal keeps every item that shifted", function(expect)
        local old = bag()
        local new = write(old, function(copy: Bag)
            table.remove(copy.items, 1)
        end)
        expect.equal(rawequal(new, old), false)
        expect.equal(#new.items, 3)
        for index = 1, 3 do
            expect.equal(rawequal(new.items[index], old.items[index + 1]), true, `item {index} is the old one`)
        end
    end)

    spec.test("a swap keeps both items, and only the changed item is new", function(expect)
        local old = bag()
        local new = write(old, function(copy: Bag)
            copy.items[1], copy.items[4] = copy.items[4], copy.items[1]
            copy.items[2].count += 1
        end)
        expect.equal(rawequal(new.items[1], old.items[4]), true, "moved to the front")
        expect.equal(rawequal(new.items[4], old.items[1]), true, "moved to the back")
        expect.equal(rawequal(new.items[2], old.items[2]), false, "changed")
        expect.equal(new.items[2].count, 3)
        expect.equal(rawequal(new.items[3], old.items[3]), true, "untouched")
    end)

    spec.test("a table changed back to what it held is the old one again", function(expect)
        local old = bag()
        local new = write(old, function(copy: Bag)
            copy.gold += 5
            copy.gold -= 5
            copy.items[3].count = 3
        end)
        expect.equal(rawequal(new, old), true)
    end)

    spec.test("a frozen table put back by the game is kept as it is", function(expect)
        local old = bag()
        local other = bag()
        local new = write(old, function(copy: Bag)
            copy.items[1] = other.items[1]
        end)
        expect.equal(rawequal(new.items[1], other.items[1]), true)
        expect.equal(rawequal(new.items[2], old.items[2]), true)
    end)

    spec.test("a buffer is copied, and given back when its bytes did not change", function(expect)
        local old: { [string]: unknown } = { kept = buffer.fromstring("abc"), written = buffer.fromstring("xyz") }
        table.freeze(old)
        local origins: { [unknown]: unknown } = {}
        local copy = copyWithOrigins(old, origins) :: { [string]: buffer } -- a deep copy of the table above
        expect.equal(rawequal(copy.written, old.written), false, "bytes of its own")
        buffer.writeu8(copy.written, 0, 65)
        expect.equal(buffer.tostring(old.written :: buffer), "xyz", "the old value is not changed through the copy")
        local new = restoreByOrigin(copy, origins) :: { [string]: unknown } -- the copy, restored
        expect.equal(rawequal(new.kept, old.kept), true, "unchanged bytes keep their identity")
        expect.equal(buffer.tostring(new.written :: buffer), "Ayz")
    end)

    spec.test("a result that holds a cycle is walked once and kept as it is", function(expect)
        local old = bag()
        local origins: { [unknown]: unknown } = {}
        local copy = copyWithOrigins(old, origins) :: { [string]: unknown } -- a deep copy of a Bag
        copy.self = copy
        local new = restoreByOrigin(copy, origins) :: { [string]: unknown } -- the copy, restored
        expect.equal(rawequal(new, copy), true, "a new value")
        expect.equal(rawequal(new.self, copy), true, "the cycle is left for the check of the slice")
        expect.equal(rawequal(new.items, old.items), true, "what did not change is shared")
    end)
end
