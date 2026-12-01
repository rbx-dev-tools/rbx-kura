-- The array combinator: round trips, the stored form, what it refuses, and the position an error
-- names.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local arrayCodec = require("./arrayCodec")
local isStorable = require("../../libraries/isStorable")
local robloxCodecs = require("../../../bench/examples/docs/codecs/robloxCodecs")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local Vector3 = roblox.Vector3
    local codec = arrayCodec(robloxCodecs.vector3(Vector3.new))

    spec.test("an array of Vector3 is stored as an array of their stored forms and comes back", function(expect)
        local value = { Vector3.new(1, 2, 3), Vector3.new(-0.5, 0, 4), Vector3.new(1, 2, 3) }
        local stored = codec.encode(value)
        expect.equal(stored, { { 1, 2, 3 }, { -0.5, 0, 4 }, { 1, 2, 3 } })
        expect.truthy(isStorable(stored), "storable")
        local decoded = codec.decode(stored)
        expect.equal(#decoded, #value, "length")
        for position, item in value do
            expect.truthy(decoded[position] == item, `item {position}`)
        end
        expect.equal(codec.encode({}), {}, "an empty array")
        expect.equal(codec.decode({}), {}, "an empty array back")
    end)

    spec.test("an array of arrays round-trips", function(expect)
        local nested = arrayCodec(codec)
        local stored = nested.encode({ { Vector3.new(1, 0, 0) }, {}, { Vector3.new(0, 1, 0), Vector3.new(0, 0, 1) } })
        expect.equal(stored, { { { 1, 0, 0 } }, {}, { { 0, 1, 0 }, { 0, 0, 1 } } })
        local decoded = nested.decode(stored)
        expect.truthy(decoded[3][2] == Vector3.new(0, 0, 1), "deep item")
        expect.equal(#decoded[2], 0, "empty inner array")
    end)

    spec.test("decode refuses a stored value that is not an array of stored items", function(expect)
        local malformed = list(
            "[]",
            5,
            { first = { 1, 2, 3 } },
            { [1] = { 1, 2, 3 }, [3] = { 1, 2, 3 } },
            { { 1, 2, 3 }, { 1, 2 } }
        )
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
        local message = expect.fails(function()
            codec.decode(list({ 1, 2, 3 }, list(1, "2", 3)))
        end)
        expect.truthy(string.find(message, "[2]", 1, true) == 1, `the position is named: {message}`)
    end)

    spec.test("encode refuses a value that is not an array of Vector3", function(expect)
        local wrong = list(
            Vector3.new(1, 2, 3),
            { Vector3.new(1, 2, 3), 5 },
            { a = Vector3.new(1, 2, 3) },
            { [2] = Vector3.new(1, 2, 3) }
        )
        for _, value in wrong do
            expect.fails(function()
                -- Wrong on purpose: the spec hands in what the codec type forbids to see it
                -- refused at run time.
                codec.encode(value :: any)
            end, `encode {tostring(value)}`)
        end
    end)
end
