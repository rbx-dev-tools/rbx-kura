-- Codecs for Roblox types page: the codec list of a slice that uses the copied module. Lune has
-- the datatypes in `@lune/roblox`, where Roblox has them as globals.
local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes
local Color3, Vector3 = roblox.Color3, roblox.Vector3

--- page
-- homeCodecs.luau. Append only: an entry that wrote data is never changed.
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(path.to.PlayerData)
local robloxCodecs = require("./robloxCodecs") -- shown: local robloxCodecs = require(path.to.robloxCodecs)

local codecs = PlayerData.codecs

-- 1: the spawn and the wall color. The shape is written here, once: an entry built from the
-- slice's current default would change with it.
local v1: PlayerData.AnyCodec = codecs.record({ spawn = Vector3.zero, wall = Color3.new() }, {
    spawn = robloxCodecs.vector3(Vector3.new),
    wall = robloxCodecs.color3(Color3.new),
})

-- 2, appended when lamps joined the home: a record entry 1 wrote still decodes with entry 1, and
-- the slice's migration step adds the lamps.
local v2: PlayerData.AnyCodec = codecs.record({ spawn = Vector3.zero, wall = Color3.new(), lamps = {} }, {
    spawn = robloxCodecs.vector3(Vector3.new),
    wall = robloxCodecs.color3(Color3.new),
    lamps = codecs.array(robloxCodecs.vector3(Vector3.new)),
})

return { v1, v2 }
--- end
