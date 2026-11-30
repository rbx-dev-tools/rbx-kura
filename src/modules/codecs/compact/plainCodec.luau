-- The codec that changes nothing: for a slice of plain values, as the inner codec of compactCodec
-- (`compactCodec(plainCodec)`). It is `Codec<any>` so it fits a slice of any type: Luau cannot
-- carry the slice's type into a codec that never looks at the value, and with `unknown` the new
-- solver would refuse it where a `Codec<T>` is expected. The core checks what `decode` returns
-- with the slice's validator right after the decode (design 10).
local PlayerDataTypes = require("../../../PlayerDataTypes")

local plainCodec: PlayerDataTypes.Codec<any> = {
    encode = function(value: any): unknown
        return value
    end,
    decode = function(stored: unknown): any
        return stored
    end,
}

return plainCodec
