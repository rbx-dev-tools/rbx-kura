-- An optional serializer that stores a slice packed into one buffer (packValue) instead of as JSON. A
-- data store keeps a buffer as its bytes in base64, so the packed form only pays when it is under
-- three quarters of the JSON one; measure it on the slice's own data first (docs/values.md).
--
--   local bag = store.slice({ key = "bag", default = BAG, serializer = compactSerializer(plainSerializer(BAG)) })
--   local base = store.slice({ key = "base", default = BASE, serializer = compactSerializer(baseSerializer) })
--
-- `inner` runs first on encode and last on decode: `plainSerializer(default)` for a slice of plain values, a
-- serializer of Roblox datatypes for one that holds them. Decode also takes a stored value that is not
-- a buffer as the plain form, so a slice can turn the compact serializer on with no migration; turning
-- it off again needs one, since a build without this serializer cannot read a buffer it wrote.
local KuraTypes = require("../../../KuraTypes")
local packValue = require("./packValue")
local unpackValue = require("./unpackValue")

local function compactSerializer<T>(inner: KuraTypes.Serializer<T>): KuraTypes.Serializer<T>
    return {
        serialize = function(value: T): unknown
            return packValue(inner.serialize(value))
        end,
        deserialize = function(stored: unknown): T
            return inner.deserialize(if type(stored) == "buffer" then unpackValue(stored) else stored)
        end,
    }
end

return compactSerializer
