-- The enum codec: round trips by name, and what it refuses.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local enumCodec = require("./enumCodec")
local isStorable = require("../../libraries/isStorable")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codec under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local codec = enumCodec(roblox.Enum.Material:GetEnumItems())

    spec.test("an enum item is stored as its name and comes back equal", function(expect)
        for _, item in roblox.Enum.Material:GetEnumItems() do
            local stored = codec.encode(item)
            expect.equal(stored, item.Name)
            expect.truthy(isStorable(stored), "storable")
            expect.truthy(codec.decode(stored) == item, `{item} round trip`)
        end
        expect.equal(codec.encode(roblox.Enum.Material.Plastic), "Plastic")
    end)

    spec.test("decode refuses a name the enum does not have", function(expect)
        local malformed = list("NoSuchMaterial", "plastic", "Top", 256, { "Plastic" })
        for _, stored in malformed do
            expect.fails(function()
                codec.decode(stored)
            end, `decode {tostring(stored)}`)
        end
    end)

    spec.test("encode refuses an item of another enum and what is not an item", function(expect)
        local wrong = list(roblox.Enum.NormalId.Top, "Plastic", 256, { Name = "Plastic" })
        for _, value in wrong do
            expect.fails(function()
                codec.encode(value)
            end, `encode {tostring(value)}`)
        end
    end)

    spec.test("the builder refuses a list that is not the items of an enum", function(expect)
        expect.fails(function()
            enumCodec({})
        end, "an empty list")
        expect.fails(function()
            enumCodec({ 1, 2 })
        end, "a list of numbers")
    end)

    spec.test("a fallback item stands for a name the enum lost, and nothing else", function(expect)
        local Material = roblox.Enum.Material
        local lenient = enumCodec(Material:GetEnumItems(), Material.Plastic)
        expect.truthy(lenient.decode("NoSuchMaterial") == Material.Plastic, "a removed item loads")
        expect.equal(lenient.encode(lenient.decode("NoSuchMaterial")), "Plastic", "and saves as the fallback")
        expect.truthy(lenient.decode("Wood") == Material.Wood, "a known name keeps its item")
        for _, stored in list(256, { "Plastic" }, true) do
            expect.fails(function()
                lenient.decode(stored)
            end, `still refused: {tostring(stored)}`)
        end
        expect.fails(function()
            enumCodec(Material:GetEnumItems(), roblox.Enum.NormalId.Top)
        end, "a fallback that is not an item of the enum")
    end)
end
