-- The codec of a BrickColor, stored as its number. A stored number that names no BrickColor is
-- refused (Roblox would quietly hand back another color for it). A game passes `BrickColor.new`
-- and gets a `Codec<BrickColor>`.
local CodecTypes = require("./CodecTypes")
local readField = require("./readField")
local readNumbers = require("./readNumbers")

local NAMES = { "Number" }

local function brickColorCodec<V>(new: (number: number) -> V): CodecTypes.Codec<V>
    return {
        encode = function(value: V): unknown
            return readNumbers(value, "BrickColor", NAMES)[1]
        end,
        decode = function(stored: unknown): V
            if type(stored) ~= "number" or stored % 1 ~= 0 then
                error(`a stored BrickColor: expected a whole number, got {tostring(stored)}`, 0)
            end
            local color = new(stored)
            if readField(color, "Number") ~= stored then
                error(`a stored BrickColor: {stored} is not the number of a BrickColor`, 0)
            end
            return color
        end,
    }
end

return brickColorCodec
