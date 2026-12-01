-- The codec of a UDim, stored as `{ scale, offset }`. A stored offset must be a whole number, as
-- Roblox holds it. A game passes `UDim.new` and gets a `Codec<UDim>`.
local CodecTypes = require("./CodecTypes")
local readNumbers = require("./readNumbers")
local storedNumbers = require("./storedNumbers")

local NAMES = { "Scale", "Offset" }
local LENGTHS = { 2 }

local function udimCodec<V>(new: (scale: number, offset: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            return readNumbers(value, "UDim", NAMES)
        end,
        decode = function(stored: unknown): V
            local numbers = storedNumbers(stored, LENGTHS, "a stored UDim")
            if numbers[2] % 1 ~= 0 then
                error("a stored UDim: the offset is not a whole number", 0)
            end
            return new(numbers[1], numbers[2])
        end,
    }
end

return udimCodec
