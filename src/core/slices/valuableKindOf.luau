-- What a valuable gave, by its shape (design 35.4): an amount, a number that is not NaN, or a set
-- of unique ids, a table of text ids to booleans. Nil for anything else.
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")

local function valuableKindOf(value: unknown): SliceTypes.ValuableKind?
    if type(value) == "number" then
        return if value == value then "amount" else nil
    end
    local set = asTable(value)
    if set == nil then
        return nil
    end
    for id, held in set do
        if type(id) ~= "string" or type(held) ~= "boolean" then
            return nil
        end
    end
    return "unique"
end

return valuableKindOf
