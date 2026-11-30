-- The codec of a Vector2, stored as `{ x, y }`. A game passes `Vector2.new` and gets a
-- `Codec<Vector2>`: the library names no Roblox type, so the constructor carries it.
local CodecTypes = require("./CodecTypes")
local readNumbers = require("./readNumbers")
local storedNumbers = require("./storedNumbers")

local NAMES = { "X", "Y" }
local LENGTHS = { 2 }

local function vector2Codec<V>(new: (x: number, y: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            return readNumbers(value, "Vector2", NAMES)
        end,
        decode = function(stored: unknown): V
            local numbers = storedNumbers(stored, LENGTHS, "a stored Vector2")
            return new(numbers[1], numbers[2])
        end,
    }
end

return vector2Codec
