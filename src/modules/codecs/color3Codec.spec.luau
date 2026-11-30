-- The Color3 codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local color3Codec = require("./color3Codec")
local isStorable = require("../../libraries/isStorable")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = color3Codec(roblox.Color3.new)

    spec.test("a Color3 is stored as { r, g, b } and comes back equal", function(expect)
        local values = {
            roblox.Color3.new(0.5, 0.25, 1),
            roblox.Color3.fromRGB(10, 128, 255),
            roblox.Color3.new(0.1, 0.2, 0.3),
            roblox.Color3.new(2, 0, 0),
        }
        for _, value in values do
            local stored = codec.encode(value)
            expect.equal(stored, { value.R, value.G, value.B })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(roblox.Color3.new(0.5, 0.25, 1)), { 0.5, 0.25, 1 })
    end)

    spec.test("decode refuses a malformed stored Color3", function(expect)
        local malformed = list("#ff0000", 0xff0000, { 1, 0 }, { 1, 0, 0, 1 }, list(1, 0, "0"), { 1, 0, 0 / 0 })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a Color3", function(expect)
        local wrong = list(5, { R = 1, G = 0, B = 0 }, roblox.Vector3.new(1, 0, 0), roblox.BrickColor.new(21))
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
