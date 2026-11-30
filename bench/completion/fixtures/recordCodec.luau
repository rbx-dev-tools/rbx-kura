-- A stand-in for `codecs.record` of the codecs module (`recordCodec(shape, fields)`, on the values
-- branch until it is merged), with its signature: the codec takes the type of the default it is
-- given as its shape. The completion fixtures are analysed, never run, so this only has to type.
local PlayerData = require("../../../src")

local function recordCodec<T>(shape: T, fields: { [string]: unknown }): PlayerData.Codec<T>
    local _ = fields
    return {
        encode = function(value: T): unknown
            return value
        end,
        decode = function(_stored: unknown): T
            return shape
        end,
    }
end

return recordCodec
