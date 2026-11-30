-- The UDim2 codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local udim2Codec = require("./udim2Codec")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = udim2Codec(roblox.UDim2.new)

    spec.test("a UDim2 is stored as its four numbers and comes back equal", function(expect)
        local values = { roblox.UDim2.new(0.5, 10, 0.25, -3), roblox.UDim2.new(), roblox.UDim2.fromScale(0.1, 0.9) }
        for _, value in values do
            local stored = codec.encode(value)
            expect.equal(stored, { value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(roblox.UDim2.new(0.5, 10, 0.25, -3)), { 0.5, 10, 0.25, -3 })
    end)

    spec.test("decode refuses a malformed stored UDim2", function(expect)
        local malformed = list(
            { 0.5, 10, 0.25 },
            { 0.5, 10, 0.25, -3, 0 },
            { 0.5, 10.5, 0.25, -3 },
            { 0.5, 10, 0.25, -3.5 },
            list(0.5, 10, "0.25", -3),
            { { 0.5, 10 }, { 0.25, -3 } },
            "UDim2"
        )
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a UDim2", function(expect)
        local wrong = list(5, roblox.UDim.new(0.5, 10), { X = roblox.UDim.new(), Y = roblox.UDim.new() })
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
