-- Serializers for Roblox types page: the serializer list of a slice that uses the copied module. Lune has
-- the datatypes in `@lune/roblox`, where Roblox has them as globals.
local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes
local Color3, Vector3 = roblox.Color3, roblox.Vector3

--- page
-- homeSerializers.luau. Append only: an entry that wrote data is never changed.
local Kura = require("../../../../src") -- shown: local Kura = require(path.to.Kura)
local robloxSerializers = require("./robloxSerializers") -- shown: local robloxSerializers = require(path.to.robloxSerializers)

local serializers = Kura.serializers

-- 1: the spawn and the wall color. The shape is written here, once: an entry built from the
-- slice's current default would change with it.
local v1: Kura.AnySerializer = serializers.record({ spawn = Vector3.zero, wall = Color3.new() }, {
    spawn = robloxSerializers.vector3(Vector3.new),
    wall = robloxSerializers.color3(Color3.new),
})

-- 2, appended when lamps joined the home: a record entry 1 wrote still decodes with entry 1, and
-- the slice's migration step adds the lamps.
local v2: Kura.AnySerializer = serializers.record({ spawn = Vector3.zero, wall = Color3.new(), lamps = {} }, {
    spawn = robloxSerializers.vector3(Vector3.new),
    wall = robloxSerializers.color3(Color3.new),
    lamps = serializers.array(robloxSerializers.vector3(Vector3.new)),
})

return { v1, v2 }
--- end
