-- The codec of a Vector3, stored as `{ x, y, z }`. A game passes `Vector3.new` and gets a
-- `Codec<Vector3>`: the library names no Roblox type, so the constructor carries it.
local CodecTypes = require("./CodecTypes")
local readNumbers = require("./readNumbers")
local storedNumbers = require("./storedNumbers")

local NAMES = { "X", "Y", "Z" }
local LENGTHS = { 3 }

local function vector3Codec<V>(new: (x: number, y: number, z: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            return readNumbers(value, "Vector3", NAMES)
        end,
        decode = function(stored: unknown): V
            local numbers = storedNumbers(stored, LENGTHS, "a stored Vector3")
            return new(numbers[1], numbers[2], numbers[3])
        end,
    }
end

return vector3Codec
