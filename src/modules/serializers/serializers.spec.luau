-- The serializers table as a game uses it: a record holding every Roblox datatype through the serializers of
-- the recipe page (docs/guides/roblox-serializers.md), arrays and maps of them, and a nested record,
-- goes to a storable form and back equal.
local SerializerTypes = require("./SerializerTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local isStorable = require("../../libraries/isStorable")
local robloxSerializers = require("../../../bench/examples/docs/serializers/robloxSerializers")
local serializers = require("./serializers")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`; the serializers under test then infer their value type as `any` too.
local roblox = require("@lune/roblox") :: any

-- No Roblox type exists here, so the datatype fields are `unknown`; a game names them.
type Room = { name: string, door: unknown }
type Plot = {
    origin: unknown,
    size: unknown,
    lamps: { unknown },
    paints: { [string]: unknown },
    floor: unknown,
    built: unknown,
    glow: unknown,
    brick: unknown,
    panel: unknown,
    margin: unknown,
    rooms: { Room },
    owner: number,
}

-- The defaults a game declares its slice with, which the records take as their shape.
local DEFAULT_ROOM: Room = { name = "", door = false }
local DEFAULT_PLOT: Plot = {
    origin = false,
    size = false,
    lamps = {},
    paints = {},
    floor = false,
    built = false,
    glow = false,
    brick = false,
    panel = false,
    margin = false,
    rooms = {},
    owner = 0,
}

local function fromUnixTimestampMillis(millis: number): { UnixTimestampMillis: number }
    return { UnixTimestampMillis = millis }
end

return function(spec: SpecTypes.Spec)
    local r = roblox
    -- No annotation: each serializer is typed by its shape, a list of rooms as a list of them.
    local roomSerializer = serializers.record(DEFAULT_ROOM, { door = robloxSerializers.cframe(r.CFrame.new) })
    local roomsSerializer: SerializerTypes.Serializer<{ Room }> = serializers.array(roomSerializer)
    local plotSerializer = serializers.record(DEFAULT_PLOT, {
        origin = robloxSerializers.cframe(r.CFrame.new),
        size = robloxSerializers.vector2(r.Vector2.new),
        lamps = serializers.array(robloxSerializers.vector3(r.Vector3.new)),
        paints = serializers.map(robloxSerializers.color3(r.Color3.new)),
        floor = robloxSerializers.enum(r.Enum.Material:GetEnumItems()),
        built = robloxSerializers.dateTime(fromUnixTimestampMillis),
        glow = robloxSerializers.numberRange(r.NumberRange.new),
        brick = robloxSerializers.brickColor(r.BrickColor.new),
        panel = robloxSerializers.udim2(r.UDim2.new),
        margin = robloxSerializers.udim(r.UDim.new),
        rooms = roomsSerializer,
    })

    spec.test("a record of every datatype goes to a storable form and comes back equal", function(expect)
        local value: Plot = {
            origin = r.CFrame.new(5, 0, -5) * r.CFrame.Angles(0, 0.7, 0),
            size = r.Vector2.new(32, 48),
            lamps = { r.Vector3.new(1, 4, 1), r.Vector3.new(-3, 4, 2.5) },
            paints = { wall = r.Color3.new(0.5, 0.25, 1), roof = r.Color3.fromRGB(200, 30, 30) },
            floor = r.Enum.Material.Marble,
            built = fromUnixTimestampMillis(1700000000123),
            glow = r.NumberRange.new(0.5, 2),
            brick = r.BrickColor.new(194),
            panel = r.UDim2.new(0.5, 10, 0, 40),
            margin = r.UDim.new(0, 8),
            rooms = { { name = "hall", door = r.CFrame.new(1, 0, 2) } },
            owner = 1234567890,
        }
        local stored = plotSerializer.serialize(value)
        expect.truthy(isStorable(stored), "storable")
        local decoded = plotSerializer.deserialize(stored)
        for _, name in { "origin", "size", "floor", "glow", "brick", "panel", "margin" } do
            -- Indexing by a name read from a list: the record type has no string indexer.
            expect.truthy((decoded :: any)[name] == (value :: any)[name], name)
        end
        expect.truthy(decoded.lamps[2] == value.lamps[2], "lamps")
        expect.equal(#decoded.lamps, 2, "lamp count")
        expect.truthy(decoded.paints.roof == value.paints.roof, "paints")
        expect.equal(decoded.built, { UnixTimestampMillis = 1700000000123 }, "built")
        expect.equal(decoded.rooms[1].name, "hall", "room name")
        expect.truthy(decoded.rooms[1].door == value.rooms[1].door, "room door")
        expect.equal(decoded.owner, 1234567890, "a field without serializer")
        local again = plotSerializer.serialize(decoded)
        expect.equal(again, stored, "encoding the decoded value gives the same stored form")
    end)

    spec.test("an error deep in the stored form names the path to it", function(expect)
        local message = expect.fails(function()
            plotSerializer.deserialize({
                rooms = { { name = "hall", door = { 1, 2, 3 } }, { name = "attic", door = { 1, 2 } } },
            })
        end)
        expect.truthy(string.find(message, "rooms: [2]: door:", 1, true) == 1, `the path is named: {message}`)
    end)
end
