-- The Vector3 codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local vector3Codec = require("./vector3Codec")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = vector3Codec(roblox.Vector3.new)

    spec.test("a Vector3 is stored as { x, y, z } and comes back equal", function(expect)
        for _, value in { roblox.Vector3.new(1.5, -2, 3e6), roblox.Vector3.zero, roblox.Vector3.new(0.1, 0.2, 0.3) } do
            local stored = codec.encode(value)
            expect.equal(stored, { value.X, value.Y, value.Z })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(roblox.Vector3.new(1.5, -2, 4)), { 1.5, -2, 4 })
    end)

    spec.test("decode refuses a malformed stored Vector3", function(expect)
        local malformed = list(
            "1,2,3",
            5,
            true,
            { 1, 2 },
            { 1, 2, 3, 4 },
            list(1, "2", 3),
            { 1, 0 / 0, 3 },
            { 1, 2, math.huge },
            { x = 1, y = 2, z = 3 },
            { [1] = 1, [2] = 2, [4] = 3 }
        )
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
        expect.fails(function()
            codec.decode(nil)
        end, "decode nil")
    end)

    spec.test("encode refuses a value that is not a finite Vector3", function(expect)
        local wrong = list(
            5,
            "abc",
            { X = 1, Y = 2, Z = 3 },
            roblox.Vector2.new(1, 2),
            roblox.Color3.new(1, 0, 0),
            roblox.Vector3.new(0 / 0, 1, 1),
            roblox.Vector3.new(math.huge, 1, 1)
        )
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
