-- A validator made from a default value (requirement A2). A value passes when it has the type of
-- the template, field by field:
--
--   a number, a string, a boolean   the same type
--   an empty table                  any table
--   an array                        every element passes the template's first element
--   a table with named fields       every field of the template is there and passes; fields the
--                                   template lacks are kept and not looked at
--
-- A map from ids to values has no fixed field: declare its default empty, or give `validate`.
local asTable = require("../../libraries/asTable")

local matches: (value: unknown, template: unknown) -> boolean

function matches(value: unknown, template: unknown): boolean
    local shape = asTable(template)
    if shape == nil then
        return type(value) == type(template)
    end
    local fields = asTable(value)
    if fields == nil then
        return false
    end
    if next(shape) == nil then
        return true
    end
    local first = shape[1]
    if first ~= nil then
        for _, item in fields do
            if not matches(item, first) then
                return false
            end
        end
        return true
    end
    for name, part in shape do
        if not matches(fields[name], part) then
            return false
        end
    end
    return true
end

local function inferValidator(default: unknown): (value: unknown) -> boolean
    return function(value: unknown): boolean
        return matches(value, default)
    end
end

return inferValidator
