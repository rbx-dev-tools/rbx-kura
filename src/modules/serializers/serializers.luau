-- The serializers module in one require (requirement S4, design 10, 30): the mechanism, not formats.
-- Combinators compose the serializer of a slice from the serializers of its fields, `bytes` stores binary
-- data, and the opt-in `compact` form packs a slice into one buffer. The library ships no serializer of
-- a Roblox datatype: a stored format it shipped would bind every game that used it for its
-- lifetime. The page "Serializers for Roblox types" (docs/guides/roblox-serializers.md) holds the code a
-- game copies for them, and how to plug in an outside serializer.
--
--     local serializers = Kura.serializers
--     local DEFAULT_HOME = { spawn = Vector3.zero, lamps = {} :: { Vector3 }, note = "" }
--     local homeSerializer = serializers.record(DEFAULT_HOME, {
--         spawn = robloxSerializers.vector3(Vector3.new), -- copied from the recipe page
--         lamps = serializers.array(robloxSerializers.vector3(Vector3.new)),
--     })
--     store.slice({ key = "home", default = DEFAULT_HOME, serializer = homeSerializer })
--
-- A record takes the default of what it encodes as its shape, so the serializer, and the slice, keep
-- the type of that default with no annotation. A slice of plain values packed into one buffer
-- uses `serializers.compact(serializers.plain(DEFAULT))`. A string of bytes (`serializers.bytes`) is stored as a
-- buffer. Every decoder raises on a malformed stored value, which refuses the load as `Corrupt`.
local arraySerializer = require("./arraySerializer")
local bytesSerializer = require("./bytesSerializer")
local compactSerializer = require("./compact/compactSerializer")
local mapSerializer = require("./mapSerializer")
local plainSerializer = require("./compact/plainSerializer")
local recordSerializer = require("./recordSerializer")

return table.freeze({
    -- Binary data: a string in the live value, a buffer in the stored one.
    bytes = bytesSerializer,
    record = recordSerializer,
    array = arraySerializer,
    map = mapSerializer,
    -- The optional compact form: a slice packed into one buffer (docs/values.md).
    compact = compactSerializer,
    plain = plainSerializer,
})
