-- The NumberRange codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local numberRangeCodec = require("./numberRangeCodec")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = numberRangeCodec(roblox.NumberRange.new)

    spec.test("a NumberRange is stored as { min, max } and comes back equal", function(expect)
        for _, value in { roblox.NumberRange.new(1, 2), roblox.NumberRange.new(3), roblox.NumberRange.new(-0.5, 0.75) } do
            local stored = codec.encode(value)
            expect.equal(stored, { value.Min, value.Max })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(roblox.NumberRange.new(1, 2)), { 1, 2 })
        expect.equal(codec.encode(roblox.NumberRange.new(3)), { 3, 3 })
    end)

    spec.test("decode refuses a malformed stored NumberRange", function(expect)
        local malformed = list(3, { 3 }, { 1, 2, 3 }, { 3, 1 }, list(1, "2"), { -math.huge, 1 })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a NumberRange", function(expect)
        local wrong = list(5, { Min = 1, Max = 2 }, roblox.Vector2.new(1, 2))
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
