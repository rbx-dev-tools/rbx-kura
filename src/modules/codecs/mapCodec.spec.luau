-- The map combinator: round trips, the stored form, what it refuses, and the key an error names.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local mapCodec = require("./mapCodec")
local robloxCodecs = require("../../../bench/examples/docs/codecs/robloxCodecs")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local Color3 = roblox.Color3
    local codec = mapCodec(robloxCodecs.color3(Color3.new))

    spec.test("a map of Color3 keeps its keys and stores each color", function(expect)
        local value = { red = Color3.new(1, 0, 0), sky = Color3.new(0.5, 0.75, 1) }
        local stored = codec.encode(value)
        expect.equal(stored, { red = { 1, 0, 0 }, sky = { 0.5, 0.75, 1 } })
        expect.truthy(isStorable(stored), "storable")
        local decoded = codec.decode(stored)
        expect.truthy(decoded.red == value.red, "red")
        expect.truthy(decoded.sky == value.sky, "sky")
        local count = 0
        for _ in decoded do
            count += 1
        end
        expect.equal(count, 2, "no other key")
        expect.equal(codec.encode({}), {}, "an empty map")
    end)

    spec.test("decode refuses a key that is not a string and a malformed value", function(expect)
        local malformed = list("map", { { 1, 0, 0 } }, { [5] = { 1, 0, 0 } }, { red = "red" })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
        local message = expect.fails(function()
            codec.decode({ red = { 1, 0, 0 }, sky = { 0.5, 0.75 } })
        end)
        expect.truthy(string.find(message, "sky:", 1, true) == 1, `the key is named: {message}`)
    end)

    spec.test("encode refuses a key that is not a string and a value that is not a Color3", function(expect)
        local wrong = list(Color3.new(1, 0, 0), { Color3.new(1, 0, 0) }, { red = "red" })
        for _, value in wrong do
            expect.fails(function()
                -- Wrong on purpose: the spec hands in what the codec type forbids to see it
                -- refused at run time.
                codec.encode(value :: any)
            end, `encode {tostring(value)}`)
        end
    end)
end
