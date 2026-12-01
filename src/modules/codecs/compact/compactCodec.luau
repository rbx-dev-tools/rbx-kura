-- An optional codec that stores a slice packed into one buffer (packValue) instead of as JSON. A
-- data store keeps a buffer as its bytes in base64, so the packed form only pays when it is under
-- three quarters of the JSON one; measure it on the slice's own data first (docs/values.md).
--
--   local bag = playerData.slice({ key = "bag", default = BAG, codec = compactCodec(plainCodec(BAG)) })
--   local base = playerData.slice({ key = "base", default = BASE, codec = compactCodec(baseCodec) })
--
-- `inner` runs first on encode and last on decode: `plainCodec(default)` for a slice of plain values, a
-- codec of Roblox datatypes for one that holds them. Decode also takes a stored value that is not
-- a buffer as the plain form, so a slice can turn the compact codec on with no migration; turning
-- it off again needs one, since a build without this codec cannot read a buffer it wrote.
local PlayerDataTypes = require("../../../PlayerDataTypes")
local packValue = require("./packValue")
local unpackValue = require("./unpackValue")

local function compactCodec<T>(inner: PlayerDataTypes.Codec<T>): PlayerDataTypes.Codec<T>
    return {
        encode = function(value: T): unknown
            return packValue(inner.encode(value))
        end,
        decode = function(stored: unknown): T
            return inner.decode(if type(stored) == "buffer" then unpackValue(stored) else stored)
        end,
    }
end

return compactCodec
