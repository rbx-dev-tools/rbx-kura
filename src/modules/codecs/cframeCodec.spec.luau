-- The CFrame codec: the short form of a CFrame that does not rotate, the exact round trip of one
-- that does, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local cframeCodec = require("./cframeCodec")
local isStorable = require("../../libraries/isStorable")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local CFrame = roblox.CFrame
    local codec = cframeCodec(CFrame.new)

    spec.test("a CFrame that does not rotate is stored as its position alone", function(expect)
        for _, value in { CFrame.new(1, 2, 3), CFrame.new(), CFrame.new(-0.5, 1e6, 0.1) } do
            local stored = codec.encode(value)
            expect.equal(stored, { value.X, value.Y, value.Z })
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        expect.equal(codec.encode(CFrame.new(1, 2, 3)), { 1, 2, 3 })
    end)

    spec.test("a CFrame that rotates is stored as its twelve components and comes back exactly", function(expect)
        local values = {
            CFrame.new(1, 2, 3) * CFrame.Angles(0.3, 0.2, 0.1),
            CFrame.Angles(0, math.pi, 0),
            CFrame.new(10, -4, 7) * CFrame.Angles(math.pi / 2, 0, 0),
            CFrame.lookAt(roblox.Vector3.new(0, 5, 0), roblox.Vector3.new(3, 1, -2)),
        }
        for _, value in values do
            local stored = codec.encode(value)
            expect.equal(stored, { value:GetComponents() })
            expect.truthy(isStorable(stored), "storable")
            local decoded = codec.decode(stored)
            expect.truthy(decoded == value, `{value} round trip`)
            expect.equal({ decoded:GetComponents() }, { value:GetComponents() }, "the same components")
        end
    end)

    spec.test("decode refuses a malformed stored CFrame", function(expect)
        local malformed = list(
            { 1, 2 },
            { 1, 2, 3, 4 },
            { 1, 2, 3, 1, 0, 0, 0, 1, 0, 0, 0 },
            { 1, 2, 3, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0 },
            { 1, 2, 3, 1, 0, 0, 0, 1, 0, 0, 0 / 0, 1 },
            list(1, "2", 3),
            { x = 1, y = 2, z = 3 },
            "1,2,3"
        )
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses a value that is not a finite CFrame", function(expect)
        local wrong = list(5, roblox.Vector3.new(1, 2, 3), { 1, 2, 3 }, CFrame.new(0 / 0, 1, 1))
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)
end
