-- The codec of a UDim2, stored as `{ xScale, xOffset, yScale, yOffset }`. Stored offsets must be
-- whole numbers. A game passes `UDim2.new` and gets a `Codec<UDim2>`.
local CodecTypes = require("./CodecTypes")
local checkDatatype = require("./checkDatatype")
local readField = require("./readField")
local readNumbers = require("./readNumbers")
local storedNumbers = require("./storedNumbers")

local NAMES = { "Scale", "Offset" }
local LENGTHS = { 4 }

local function udim2Codec<V>(
    new: (xScale: number, xOffset: number, yScale: number, yOffset: number) -> V
): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            checkDatatype(value, "UDim2")
            local x = readNumbers(readField(value, "X"), "UDim", NAMES)
            local y = readNumbers(readField(value, "Y"), "UDim", NAMES)
            return { x[1], x[2], y[1], y[2] }
        end,
        decode = function(stored: unknown): V
            local numbers = storedNumbers(stored, LENGTHS, "a stored UDim2")
            if numbers[2] % 1 ~= 0 or numbers[4] % 1 ~= 0 then
                error("a stored UDim2: an offset is not a whole number", 0)
            end
            return new(numbers[1], numbers[2], numbers[3], numbers[4])
        end,
    }
end

return udim2Codec
