-- The BrickColor codec: round trips, the stored form, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local brickColorCodec = require("./brickColorCodec")
local isStorable = require("../../libraries/isStorable")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = brickColorCodec(roblox.BrickColor.new)

    spec.test("a BrickColor is stored as its number and comes back equal", function(expect)
        for _, number in { 1, 21, 194, 1004 } do
            local value = roblox.BrickColor.new(number)
            local stored = codec.encode(value)
            expect.equal(stored, number)
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
    end)

    spec.test("decode refuses a number that names no BrickColor, and what is not a number", function(expect)
        local malformed = list(99999, -1, 21.5, 0 / 0, "Bright red", { 21 })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a BrickColor", function(expect)
        local wrong = list(21, "Bright red", { Number = 21 }, roblox.Color3.new(1, 0, 0))
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
