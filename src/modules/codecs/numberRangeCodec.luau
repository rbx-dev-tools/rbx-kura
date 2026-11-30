-- The codec of a NumberRange, stored as `{ min, max }`. A stored range whose minimum is above its
-- maximum is refused, not swapped. A game passes `NumberRange.new` and gets a
-- `Codec<NumberRange>`.
local CodecTypes = require("./CodecTypes")
local readNumbers = require("./readNumbers")
local storedNumbers = require("./storedNumbers")

local NAMES = { "Min", "Max" }
local LENGTHS = { 2 }

local function numberRangeCodec<V>(new: (min: number, max: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            return readNumbers(value, "NumberRange", NAMES)
        end,
        decode = function(stored: unknown): V
            local numbers = storedNumbers(stored, LENGTHS, "a stored NumberRange")
            if numbers[1] > numbers[2] then
                error("a stored NumberRange: the minimum is above the maximum", 0)
            end
            return new(numbers[1], numbers[2])
        end,
    }
end

return numberRangeCodec
