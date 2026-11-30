-- The compact form round-trips every storable value exactly, is denser than JSON on repeated keys
-- and small numbers, and refuses what a data store refuses.
local SpecTypes = require("../../../../bench/spec/SpecTypes")
local measureBytes = require("../../../libraries/measureBytes")
local packValue = require("./packValue")
local stableEncode = require("../../../../bench/fakes/stableEncode")
local unpackValue = require("./unpackValue")

return function(spec: SpecTypes.Spec)
    spec.test("every kind of storable value comes back equal", function(expect)
        local blob = buffer.create(5)
        buffer.writestring(blob, 0, "\0\1\2\255x")
        local values: { unknown } = {
            true,
            false,
            0,
            245,
            246,
            -1,
            2 ^ 53,
            -(2 ^ 53),
            2 ^ 53 + 2,
            0.5,
            0.1,
            -0.1,
            1e300,
            -1e-300,
            "",
            "a",
            "héllo",
            string.rep("long text ", 50),
            {},
            { 1, 2, 3 },
            { a = 1, b = { c = "d" } },
            blob,
            { blob = blob, list = { blob, blob } },
        }
        for index, value in values do
            expect.equal(stableEncode(unpackValue(packValue(value))), stableEncode(value), `value {index}`)
        end
        local zero = unpackValue(packValue(-0.0))
        expect.equal(1 / (zero :: number), -math.huge, "negative zero keeps its sign") -- a number went in
    end)

    spec.test("repeated keys and names are written once", function(expect)
        local items: { unknown } = {}
        for index = 1, 200 do
            table.insert(items, { id = `sword-{index % 7}`, level = index % 50, rarity = "common", owned = true })
        end
        local value = { items = items }
        local packed = packValue(value)
        expect.equal(stableEncode(unpackValue(packed)), stableEncode(value))
        expect.truthy(buffer.len(packed) * 4 < measureBytes(value), "under a quarter of the JSON size")
    end)

    spec.test("a value a data store refuses is refused", function(expect)
        expect.fails(function()
            packValue({ n = 0 / 0 })
        end, "NaN")
        expect.fails(function()
            packValue({ 1, 2, name = "mixed" })
        end, "mixed keys")
        expect.fails(function()
            packValue({ f = print })
        end, "a function")
    end)

    spec.test("a corrupt buffer is refused, never read as something else", function(expect)
        local good = packValue({ name = "sword", level = 300 })
        local function cut(size: number): buffer
            local part = buffer.create(size)
            buffer.copy(part, 0, good, 0, size)
            return part
        end
        for size = 0, buffer.len(good) - 1 do
            expect.fails(function()
                unpackValue(cut(size))
            end, `cut to {size} bytes`)
        end
        local longer = buffer.create(buffer.len(good) + 1)
        buffer.copy(longer, 0, good)
        expect.fails(function()
            unpackValue(longer)
        end, "a byte left over")
        local function bytes(...: number): buffer
            local list = { ... }
            local made = buffer.create(#list)
            for index, byte in list do
                buffer.writeu8(made, index - 1, byte)
            end
            return made
        end
        expect.fails(function()
            unpackValue(bytes(2, 10))
        end, "an unknown version")
        expect.fails(function()
            unpackValue(bytes(1, 6, 3))
        end, "a reference to a string not seen")
        expect.fails(function()
            unpackValue(bytes(1, 6, 2, 255))
        end, "a string that is not UTF-8")
        expect.fails(function()
            unpackValue(bytes(1, 8, 2, 2, 97, 10, 2, 97, 11))
        end, "a key given twice")
        expect.fails(function()
            unpackValue(bytes(1, 7, 200, 1))
        end, "a count larger than the bytes left")
        local deep = buffer.create(300)
        buffer.writeu8(deep, 0, 1)
        for index = 1, 299 do
            buffer.writeu8(deep, index, 7)
        end
        expect.fails(function()
            unpackValue(deep)
        end, "a nesting deeper than the limit")
    end)
end
