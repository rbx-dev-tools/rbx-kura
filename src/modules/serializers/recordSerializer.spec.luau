-- The record combinator: fields with a serializer go through it, the others are kept as they are, a
-- missing field stays missing, and an error names its field.
local SerializerTypes = require("./SerializerTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local isStorable = require("../../libraries/isStorable")
local recordSerializer = require("./recordSerializer")
local robloxSerializers = require("../../../bench/examples/docs/serializers/robloxSerializers")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the serializer under test then infers its value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- No Roblox type exists here, so the datatype fields are `unknown`; a game names CFrame and
-- Enum.Material.
type Home = { spawn: unknown?, floor: unknown?, name: string, tags: { string }? }
local DEFAULT_HOME: Home = { name = "" }

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    local CFrame, Material = roblox.CFrame, roblox.Enum.Material
    local homeSerializer = recordSerializer(DEFAULT_HOME, {
        spawn = robloxSerializers.cframe(CFrame.new),
        floor = robloxSerializers.enum(Material:GetEnumItems()),
    })

    spec.test("fields with a serializer are encoded, the others kept as they are", function(expect)
        local tags = { "cosy", "blue" }
        local value: Home = { spawn = CFrame.new(1, 2, 3), floor = Material.Wood, name = "Home", tags = tags }
        local stored = homeSerializer.serialize(value)
        expect.equal(stored, { spawn = { 1, 2, 3 }, floor = "Wood", name = "Home", tags = { "cosy", "blue" } })
        expect.truthy(isStorable(stored), "storable")
        local fields = asTable(stored)
        expect.truthy(fields ~= nil and fields.tags == tags, "a field without serializer is kept, not copied")
        local decoded = homeSerializer.deserialize(stored)
        expect.truthy(decoded.spawn == value.spawn, "spawn")
        expect.truthy(decoded.floor == Material.Wood, "floor")
        expect.equal(decoded.name, "Home", "name")
        expect.truthy(decoded.tags == tags, "kept again on decode")
    end)

    spec.test("a missing field stays missing", function(expect)
        local stored = homeSerializer.serialize({ name = "Empty" })
        expect.equal(stored, { name = "Empty" })
        expect.equal(homeSerializer.deserialize(stored), { name = "Empty" })
        expect.equal(homeSerializer.deserialize({}), {}, "an empty record")
    end)

    spec.test("decode refuses a record that is not a table and a malformed field", function(expect)
        local malformed = list("home", 5, { floor = "NoSuchMaterial" }, { spawn = { 1, 2 } })
        for _, stored in malformed do
            expect.fails(function()
                homeSerializer.deserialize(stored)
            end, `decode {tostring(stored)}`)
        end
        local message = expect.fails(function()
            homeSerializer.deserialize({ spawn = { 1, 2, 3 }, floor = "Velvet" })
        end)
        expect.truthy(string.find(message, "floor:", 1, true) == 1, `the field is named: {message}`)
    end)

    spec.test("encode refuses a value that is not a table and a field of the wrong datatype", function(expect)
        local wrong = list(5, "home", { spawn = roblox.Vector3.new(1, 2, 3) }, { floor = "Wood" })
        for _, value in wrong do
            expect.fails(function()
                -- Wrong on purpose: the spec hands in what the serializer type forbids to see it
                -- refused at run time.
                homeSerializer.serialize(value :: any)
            end, `encode {tostring(value)}`)
        end
    end)

    spec.test("a record is typed by its shape, which must be a table", function(expect)
        -- With no annotation the serializer is a Serializer<Home>: the assignment checks it under both solvers.
        local typed: SerializerTypes.Serializer<Home> = homeSerializer
        expect.equal(typed.deserialize({ name = "Typed" }).name, "Typed")
        local message = expect.fails(function()
            recordSerializer(5, {})
        end)
        expect.truthy(string.find(message, "shape", 1, true) ~= nil, message)
    end)
end
