-- Reads the stored form of a datatype for a decoder: an array of finite numbers whose length is
-- one of `lengths`. Raises on anything else, so the load of a corrupt record is refused.
local arrayLength = require("./arrayLength")
local asTable = require("../../libraries/asTable")
local isFiniteNumber = require("../../libraries/isFiniteNumber")

local function storedNumbers(stored: unknown, lengths: { number }, what: string): { number }
    local items = asTable(stored)
    if items == nil then
        error(`{what}: expected an array of numbers, got a {type(stored)}`, 0)
    end
    local length = arrayLength(items, what)
    if table.find(lengths, length) == nil then
        error(`{what}: expected {table.concat(lengths, " or ")} numbers, got {length}`, 0)
    end
    local numbers: { number } = {}
    for position = 1, length do
        local item = items[position]
        if type(item) ~= "number" or not isFiniteNumber(item) then
            error(`{what}: item {position} is not a finite number`, 0)
        end
        numbers[position] = item
    end
    return numbers
end

return storedNumbers
