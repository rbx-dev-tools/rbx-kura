-- The codecs module in one require (requirement S4, design 10, 30): the mechanism, not formats.
-- Combinators compose the codec of a slice from the codecs of its fields, `bytes` stores binary
-- data, and the opt-in `compact` form packs a slice into one buffer. The library ships no codec of
-- a Roblox datatype: a stored format it shipped would bind every game that used it for its
-- lifetime. The page "Codecs for Roblox types" (docs/guides/roblox-codecs.md) holds the code a
-- game copies for them, and how to plug in an outside serializer.
--
--     local codecs = PlayerData.codecs
--     local DEFAULT_HOME = { spawn = Vector3.zero, lamps = {} :: { Vector3 }, note = "" }
--     local homeCodec = codecs.record(DEFAULT_HOME, {
--         spawn = robloxCodecs.vector3(Vector3.new), -- copied from the recipe page
--         lamps = codecs.array(robloxCodecs.vector3(Vector3.new)),
--     })
--     playerData.slice({ key = "home", default = DEFAULT_HOME, codec = homeCodec })
--
-- A record takes the default of what it encodes as its shape, so the codec, and the slice, keep
-- the type of that default with no annotation. A slice of plain values packed into one buffer
-- uses `codecs.compact(codecs.plain(DEFAULT))`. A string of bytes (`codecs.bytes`) is stored as a
-- buffer. Every decoder raises on a malformed stored value, which refuses the load as `Corrupt`.
local arrayCodec = require("./arrayCodec")
local bytesCodec = require("./bytesCodec")
local compactCodec = require("./compact/compactCodec")
local mapCodec = require("./mapCodec")
local plainCodec = require("./compact/plainCodec")
local recordCodec = require("./recordCodec")

return table.freeze({
    -- Binary data: a string in the live value, a buffer in the stored one.
    bytes = bytesCodec,
    record = recordCodec,
    array = arrayCodec,
    map = mapCodec,
    -- The optional compact form: a slice packed into one buffer (docs/values.md).
    compact = compactCodec,
    plain = plainCodec,
})
