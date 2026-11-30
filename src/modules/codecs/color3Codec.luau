-- The codec of a Color3, stored as `{ r, g, b }`, the channels as Roblox holds them (0 to 1, or
-- beyond for a color built so). A game passes `Color3.new` and gets a `Codec<Color3>`.
local CodecTypes = require("./CodecTypes")
local readNumbers = require("./readNumbers")
local storedNumbers = require("./storedNumbers")

local NAMES = { "R", "G", "B" }
local LENGTHS = { 3 }

local function color3Codec<V>(new: (r: number, g: number, b: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            return readNumbers(value, "Color3", NAMES)
        end,
        decode = function(stored: unknown): V
            local numbers = storedNumbers(stored, LENGTHS, "a stored Color3")
            return new(numbers[1], numbers[2], numbers[3])
        end,
    }
end

return color3Codec
