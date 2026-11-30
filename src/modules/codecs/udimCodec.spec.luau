-- The UDim codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local udimCodec = require("./udimCodec")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = udimCodec(roblox.UDim.new)

    spec.test("a UDim is stored as { scale, offset } and comes back equal", function(expect)
        for _, value in { roblox.UDim.new(0.5, 10), roblox.UDim.new(0, -3), roblox.UDim.new(0.3, 0) } do
            local stored = codec.encode(value)
            expect.equal(stored, { value.Scale, value.Offset })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(roblox.UDim.new(0.5, 10)), { 0.5, 10 })
    end)

    spec.test("decode refuses a malformed stored UDim", function(expect)
        local malformed = list(0.5, { 0.5 }, { 0.5, 10, 1 }, { 0.5, 10.5 }, list("0.5", 10), { 0.5, math.huge })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a UDim", function(expect)
        local wrong = list(5, { Scale = 0.5, Offset = 10 }, roblox.UDim2.new(0.5, 10, 0, 0))
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
