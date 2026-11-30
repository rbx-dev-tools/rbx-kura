-- The codec of a DateTime, stored as its `UnixTimestampMillis`. A game passes
-- `DateTime.fromUnixTimestampMillis` and gets a `Codec<DateTime>`.
--
-- Unlike the other datatypes, encode does not check `typeof(value) == "DateTime"`: Lune has no
-- DateTime, and the stand-in a Lune tool or spec builds is a table. So any value whose
-- `UnixTimestampMillis` is a whole finite number is accepted.
local CodecTypes = require("./CodecTypes")
local isFiniteNumber = require("../../libraries/isFiniteNumber")
local readField = require("./readField")

local function dateTimeCodec<V>(fromUnixTimestampMillis: (millis: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            local millis = readField(value, "UnixTimestampMillis")
            if type(millis) ~= "number" or not isFiniteNumber(millis) or millis % 1 ~= 0 then
                error(`expected a DateTime, got a {typeof(value)}`, 0)
            end
            return millis
        end,
        decode = function(stored: unknown): V
            if type(stored) ~= "number" or not isFiniteNumber(stored) or stored % 1 ~= 0 then
                error(`a stored DateTime: expected a whole number of milliseconds, got {tostring(stored)}`, 0)
            end
            return fromUnixTimestampMillis(stored)
        end,
    }
end

return dateTimeCodec
