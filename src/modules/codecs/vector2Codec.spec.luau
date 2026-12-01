-- The Vector2 codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local vector2Codec = require("./vector2Codec")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = vector2Codec(roblox.Vector2.new)

    spec.test("a Vector2 is stored as { x, y } and comes back equal", function(expect)
        for _, value in { roblox.Vector2.new(1.5, -2), roblox.Vector2.zero, roblox.Vector2.new(0.1, 1e7) } do
            local stored = codec.encode(value)
            expect.equal(stored, { value.X, value.Y })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(roblox.Vector2.new(1.5, -2)), { 1.5, -2 })
    end)

    spec.test("decode refuses a malformed stored Vector2", function(expect)
        local malformed = list("1,2", 5, { 1 }, { 1, 2, 3 }, list(1, "2"), { 0 / 0, 1 }, { x = 1, y = 2 })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a finite Vector2", function(expect)
        local wrong = list(5, { X = 1, Y = 2 }, roblox.Vector3.new(1, 2, 3), roblox.Vector2.new(0 / 0, 1))
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
