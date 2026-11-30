-- The codecs module in one require (requirement S4, design 10): builders of codecs for Roblox
-- datatypes, and combinators that compose them into the codec of a slice. Each datatype builder
-- takes the constructor from the game, so the library names no Roblox type and runs in Lune too.
--
--     local codecs = require(path.to.codecs)
--     local DEFAULT_HOME = { spawn = CFrame.new(), floor = Enum.Material.Wood, lamps = {} :: { Vector3 } }
--     local homeCodec = codecs.record(DEFAULT_HOME, {
--         spawn = codecs.cframe(CFrame.new),
--         floor = codecs.enum(Enum.Material:GetEnumItems()),
--         lamps = codecs.array(codecs.vector3(Vector3.new)),
--     })
--     playerData.slice({ key = "home", default = DEFAULT_HOME, codec = homeCodec })
--
-- A record takes the default of what it encodes as its shape, so the codec, and the slice, keep
-- the type of that default with no annotation. A slice of plain values packed into one buffer
-- uses `codecs.compact(codecs.plain(DEFAULT))`.
--
-- Stored forms: Vector2 `{ x, y }`, Vector3 `{ x, y, z }`, CFrame `{ x, y, z }` or its twelve
-- components, Color3 `{ r, g, b }`, UDim `{ scale, offset }`, UDim2 the four numbers, NumberRange
-- `{ min, max }`, BrickColor its number, DateTime its Unix time in milliseconds, an enum item its
-- name, a string of bytes (`codecs.bytes`) a buffer. Every decoder raises on a malformed stored
-- value, which refuses the load as `Corrupt`.
local arrayCodec = require("./arrayCodec")
local brickColorCodec = require("./brickColorCodec")
local bytesCodec = require("./bytesCodec")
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
    -- Binary data: a string in the live value, a buffer in the stored one.
    bytes = bytesCodec,
    record = recordCodec,
    array = arrayCodec,
    map = mapCodec,
    -- The optional compact form: a slice packed into one buffer (docs/values.md).
    compact = compactCodec,
    plain = plainCodec,
})
