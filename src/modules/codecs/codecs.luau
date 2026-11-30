-- The codecs module in one require (requirement S4, design 10): builders of codecs for Roblox
-- datatypes, and combinators that compose them into the codec of a slice. Each datatype builder
-- takes the constructor from the game, so the library names no Roblox type and runs in Lune too.
--
--     local codecs = require(path.to.codecs)
--     type Home = { spawn: CFrame, floor: Enum.Material, lamps: { Vector3 }, name: string }
--     local homeCodec: PlayerDataTypes.Codec<Home> = codecs.record({
--         spawn = codecs.cframe(CFrame.new),
--         floor = codecs.enum(Enum.Material:GetEnumItems()),
--         lamps = codecs.array(codecs.vector3(Vector3.new)),
--     })
--     playerData.slice({ key = "home", default = DEFAULT_HOME, codec = homeCodec })
--
-- Stored forms: Vector2 `{ x, y }`, Vector3 `{ x, y, z }`, CFrame `{ x, y, z }` or its twelve
-- components, Color3 `{ r, g, b }`, UDim `{ scale, offset }`, UDim2 the four numbers, NumberRange
-- `{ min, max }`, BrickColor its number, DateTime its Unix time in milliseconds, an enum item its
-- name. Every decoder raises on a malformed stored value, which refuses the load as `Corrupt`.
local arrayCodec = require("./arrayCodec")
local brickColorCodec = require("./brickColorCodec")
local cframeCodec = require("./cframeCodec")
local color3Codec = require("./color3Codec")
local compactCodec = require("./compact/compactCodec")
local dateTimeCodec = require("./dateTimeCodec")
local enumCodec = require("./enumCodec")
local mapCodec = require("./mapCodec")
local numberRangeCodec = require("./numberRangeCodec")
local plainCodec = require("./compact/plainCodec")
local recordCodec = require("./recordCodec")
local udim2Codec = require("./udim2Codec")
local udimCodec = require("./udimCodec")
local vector2Codec = require("./vector2Codec")
local vector3Codec = require("./vector3Codec")

return table.freeze({
    vector2 = vector2Codec,
    vector3 = vector3Codec,
    cframe = cframeCodec,
    color3 = color3Codec,
    udim = udimCodec,
    udim2 = udim2Codec,
    enum = enumCodec,
    dateTime = dateTimeCodec,
    numberRange = numberRangeCodec,
    brickColor = brickColorCodec,
    record = recordCodec,
    array = arrayCodec,
    map = mapCodec,
    -- The optional compact form: a slice packed into one buffer (docs/values.md).
    compact = compactCodec,
    plain = plainCodec,
})
