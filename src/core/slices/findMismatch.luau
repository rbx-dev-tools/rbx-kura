-- Where a value first differs from the shape of a default (requirement A2), as the path of the
-- part and what was expected there (`items[3].level: a number expected, got a string`), or nil
-- when it has the shape, field by field:
--
--   a number, a string, a boolean   the same type
--   an empty table                  any table
--   an array                        every element has the shape of the template's first element
--   a table with named fields       every field of the template is there and has its shape; fields
--                                   the template lacks are kept and not looked at
--
-- `passed` keeps the tables frozen whole (`deepFrozen`) that already had the shape of a part of the
-- template: such a table cannot have changed, so a later value that shares it is not walked into
-- it again, and an edit of a big slice costs only its new tables (design 19.4). The path is built
-- on the way back from a mismatch only, so a value that passes pays nothing for it.
local asTable = require("../../libraries/asTable")
local deepFrozen = require("../../libraries/deepFrozen")

local find: (value: unknown, template: unknown, passed: { [unknown]: unknown }) -> string?

local function described(value: unknown): string
    local kind = type(value)
    return if kind == "nil" then "nothing" elseif kind == "table" then "a table" else `a {kind}`
end

local function under(key: unknown, problem: string): string
    local step = if type(key) == "string" then key else `[{tostring(key)}]`
    if string.sub(problem, 1, 1) == "[" or string.sub(problem, 1, 1) == ":" then
        return step .. problem
    end
    return `{step}.{problem}`
end

function find(value: unknown, template: unknown, passed: { [unknown]: unknown }): string?
    local shape = asTable(template)
    if shape == nil then
        if type(value) == type(template) then
            return nil
        end
        return `: {described(template)} expected, got {described(value)}`
    end
    local fields = asTable(value)
    if fields == nil then
        return `: a table expected, got {described(value)}`
    elseif next(shape) == nil or passed[fields] == shape then
        return nil
    end
    local first = shape[1]
    if first ~= nil then
        for key, item in fields do
            local problem = find(item, first, passed)
            if problem ~= nil then
                return under(key, problem)
            end
        end
    else
        for name, part in shape do
            local problem = find(fields[name], part, passed)
            if problem ~= nil then
                return under(name, problem)
            end
        end
    end
    if deepFrozen[fields] then
        passed[fields] = shape
    end
    return nil
end

local function findMismatch(value: unknown, template: unknown, passed: { [unknown]: unknown }): string?
    local problem = find(value, template, passed)
    if problem == nil then
        return nil
    end
    -- A mismatch at the root has no path in front of it.
    return if string.sub(problem, 1, 2) == ": " then string.sub(problem, 3) else problem
end

return findMismatch
