-- The serializer that changes nothing: for a slice of plain values, as the inner serializer of compactSerializer
-- (`compactSerializer(plainSerializer(DEFAULT))`). It takes the slice's default as its shape, only for its
-- type, so the serializer is a `Serializer<T>` of the slice's type: Luau cannot carry that type into a serializer
-- that never looks at the value otherwise. The core checks what `deserialize` returns with the slice's
-- validator right after the decode (design 10).
local KuraTypes = require("../../../KuraTypes")

local function plainSerializer<T>(_shape: T): KuraTypes.Serializer<T>
    return {
        serialize = function(value: T): unknown
            return value
        end,
        deserialize = function(stored: unknown): T
            -- The stored value as it is: the slice's validator checks it right after (design 10).
            return stored :: T
        end,
    }
end

return plainSerializer
