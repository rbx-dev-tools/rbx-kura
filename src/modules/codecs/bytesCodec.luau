-- The codec of binary data: an immutable string in the live value, any bytes, stored as a buffer.
-- A live value holds no buffer, since a buffer cannot be frozen and could be changed in place
-- (checkSlice, docs/values.md); a string cannot. The data store then keeps the bytes as JSONEncode
-- writes a buffer, compressed by zstd when that pays, and a string with bytes that are not UTF-8,
-- which a data store refuses as a string, is stored whole:
--
--     codecs.record(DEFAULT_PLOT, { thumbnail = codecs.bytes })
--
-- Decode also takes a stored string as it is, so a field that held a valid UTF-8 string turns
-- the codec on with no migration.
local CodecTypes = require("./CodecTypes")

local bytesCodec: CodecTypes.Codec<string> = {
    encode = function(value: string): unknown
        if type(value) ~= "string" then
            error(`expected a string of bytes, got a {typeof(value)}`, 0)
        end
        return buffer.fromstring(value)
    end,
    decode = function(stored: unknown): string
        if type(stored) == "buffer" then
            return buffer.tostring(stored)
        elseif type(stored) == "string" then
            return stored
        end
        error(`a stored string of bytes: expected a buffer, got a {typeof(stored)}`, 0)
    end,
}

return bytesCodec
