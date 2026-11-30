-- The codec that changes nothing: for a slice of plain values, as the inner codec of compactCodec
-- (`compactCodec(plainCodec(DEFAULT))`). It takes the slice's default as its shape, only for its
-- type, so the codec is a `Codec<T>` of the slice's type: Luau cannot carry that type into a codec
-- that never looks at the value otherwise. The core checks what `decode` returns with the slice's
-- validator right after the decode (design 10).
local PlayerDataTypes = require("../../../PlayerDataTypes")

local function plainCodec<T>(_shape: T): PlayerDataTypes.Codec<T>
    return {
        encode = function(value: T): unknown
            return value
        end,
        decode = function(stored: unknown): T
            -- The stored value as it is: the slice's validator checks it right after (design 10).
            return stored :: T
        end,
    }
end

return plainCodec
