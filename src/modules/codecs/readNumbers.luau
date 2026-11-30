-- Reads numeric properties of a Roblox datatype, in the given order, for an encoder. Raises when
-- the value is not of that datatype or when one of the properties is not a finite number, so a
-- codec never stores what it would not give back.
local checkDatatype = require("./checkDatatype")
local isFiniteNumber = require("../../libraries/isFiniteNumber")
local readField = require("./readField")

local function readNumbers(value: unknown, datatype: string, names: { string }): { number }
    checkDatatype(value, datatype)
    local numbers: { number } = {}
    for _, name in names do
        local field = readField(value, name)
        if type(field) ~= "number" or not isFiniteNumber(field) then
            error(`a {datatype} whose {name} is not a finite number`, 0)
        end
        table.insert(numbers, field)
    end
    return numbers
end

return readNumbers
