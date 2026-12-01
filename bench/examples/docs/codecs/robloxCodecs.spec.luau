-- The codecs of the Codecs for Roblox types page (S4): every datatype goes to a storable form and
-- back equal, and each decoder refuses a malformed stored form, so a load of a corrupt record is
-- refused. The datatypes are Lune's (`@lune/roblox`); DateTime, which Lune lacks, is a stand-in.
local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local isStorable = require("../../../../src/libraries/isStorable")
local robloxCodecs = require("./robloxCodecs")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the codecs under test then infer their value type as `any` too.
local r = require("@lune/roblox") :: any

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

local function fromUnixTimestampMillis(millis: number): { UnixTimestampMillis: number }
    return { UnixTimestampMillis = millis }
end

type Stores = { codec: PlayerData.AnyCodec, value: unknown, form: unknown }
type Refuses = { codec: PlayerData.AnyCodec, malformed: { unknown } }

local function stores(codec: PlayerData.AnyCodec, value: unknown, form: unknown): Stores
    return { codec = codec, value = value, form = form }
end

local function refuses(codec: PlayerData.AnyCodec, malformed: { unknown }): Refuses
    return { codec = codec, malformed = malformed }
end

return function(spec: SpecTypes.Spec)
    spec.test("each datatype is stored in its documented form and comes back equal", function(expect)
        local rotated = r.CFrame.new(1, 2, 3) * r.CFrame.Angles(0, math.pi / 2, 0)
        local cases = {
            stores(robloxCodecs.vector2(r.Vector2.new), r.Vector2.new(1.5, -2), { 1.5, -2 }),
            stores(robloxCodecs.vector3(r.Vector3.new), r.Vector3.new(1.5, -2, 3e6), { 1.5, -2, 3e6 }),
            stores(robloxCodecs.cframe(r.CFrame.new), r.CFrame.new(1, 2, 3), { 1, 2, 3 }),
            stores(robloxCodecs.cframe(r.CFrame.new), rotated, { rotated:GetComponents() }),
            stores(robloxCodecs.color3(r.Color3.new), r.Color3.new(1, 0.5, 0), { 1, 0.5, 0 }),
            stores(robloxCodecs.udim(r.UDim.new), r.UDim.new(0.5, 12), { 0.5, 12 }),
            stores(robloxCodecs.udim2(r.UDim2.new), r.UDim2.new(0.5, 12, 1, -4), { 0.5, 12, 1, -4 }),
            stores(robloxCodecs.enum(r.Enum.Material:GetEnumItems()), r.Enum.Material.Wood, "Wood"),
            stores(robloxCodecs.numberRange(r.NumberRange.new), r.NumberRange.new(1, 4), { 1, 4 }),
            stores(robloxCodecs.brickColor(r.BrickColor.new), r.BrickColor.new(194), 194),
        }
        for _, case in cases do
            local codec, value, form = case.codec, case.value, case.form
            local stored = codec.encode(value)
            expect.equal(stored, form, tostring(value))
            expect.truthy(isStorable(stored), `{value} storable`)
            expect.truthy(codec.decode(stored) == value, `{value} round trip`)
        end
        local dateTime = robloxCodecs.dateTime(fromUnixTimestampMillis)
        expect.equal(dateTime.encode(fromUnixTimestampMillis(1700000000123)), 1700000000123)
        expect.equal(dateTime.decode(1700000000123), { UnixTimestampMillis = 1700000000123 })
    end)

    spec.test("each decoder refuses a malformed stored form", function(expect)
        local cases = {
            refuses(
                robloxCodecs.vector3(r.Vector3.new),
                list("1,2,3", { 1, 2 }, { 1, 0 / 0, 3 }, { x = 1, y = 2, z = 3 })
            ),
            refuses(robloxCodecs.cframe(r.CFrame.new), list({ 1, 2, 3, 4 }, { [1] = 1, [2] = 2, [4] = 3 })),
            refuses(robloxCodecs.udim(r.UDim.new), list({ 0.5, 1.5 })),
            refuses(robloxCodecs.udim2(r.UDim2.new), list({ 0.5, 1, 0.5, 2.5 })),
            refuses(robloxCodecs.enum(r.Enum.Material:GetEnumItems()), list("NoSuchMaterial", 5)),
            refuses(robloxCodecs.numberRange(r.NumberRange.new), list({ 4, 1 })),
            refuses(robloxCodecs.brickColor(r.BrickColor.new), list(1.5, "194")),
            refuses(robloxCodecs.dateTime(fromUnixTimestampMillis), list(1.5, "2026-01-01", math.huge)),
        }
        for _, case in cases do
            for _, stored in case.malformed do
                expect.fails(function()
                    case.codec.decode(stored)
                end, `decode {tostring(stored)}`)
            end
        end
    end)

    spec.test("each encoder refuses a value of another datatype or not finite", function(expect)
        local vector3 = robloxCodecs.vector3(r.Vector3.new)
        for _, value in list(5, { X = 1, Y = 2, Z = 3 }, r.Vector2.new(1, 2), r.Vector3.new(0 / 0, 1, 1)) do
            expect.fails(function()
                vector3.encode(value)
            end, `encode {tostring(value)}`)
        end
        expect.fails(function()
            robloxCodecs.enum(r.Enum.Material:GetEnumItems()).encode(r.Enum.KeyCode.A)
        end, "an item of another enum")
    end)

    spec.test("an enum with a fallback decodes a name the enum lost as the fallback", function(expect)
        local codec = robloxCodecs.enum(r.Enum.Material:GetEnumItems(), r.Enum.Material.Plastic)
        expect.truthy(codec.decode("NoSuchMaterial") == r.Enum.Material.Plastic, "fallback")
        expect.truthy(codec.decode("Wood") == r.Enum.Material.Wood, "a known name")
    end)
end
