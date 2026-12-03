-- The value a change leaves in a slice (`ReadBackTypes.Change`), as a new table: the value given is
-- not touched, so the same function is the `run` of an operation, the edit of an update, and the
-- model the property compares with. Nil when the change does not fit the value (its path leads
-- nowhere, or to a part of another kind): the game refuses it, and nothing changes.
local ReadBackTypes = require("./ReadBackTypes")
local asTable = require("../../src/libraries/asTable")
local deepCopy = require("../../src/libraries/deepCopy")

local function applyChange(value: unknown, change: ReadBackTypes.Change): { [string]: unknown }?
    local root = asTable(deepCopy(value))
    if root == nil then
        return nil
    end
    local path = change.path
    local holder: { [unknown]: unknown } = root
    local last = #path
    -- "remove" and "set"/"add" act on the key at the end of the path, in its holder; "insert",
    -- "append" and "pop" on the table the whole path names.
    local stop = if change.kind == "insert" or change.kind == "append" or change.kind == "pop" then last else last - 1
    for index = 1, stop do
        local inner = asTable(holder[path[index]])
        if inner == nil then
            return nil
        end
        holder = inner
    end
    local key: unknown = path[last]
    local kind = change.kind
    if kind == "set" then
        if key == nil or holder[key] == nil or type(holder[key]) ~= type(change.value) then
            return nil
        end
        holder[key] = change.value
    elseif kind == "add" then
        local current, amount = holder[key], change.value
        if type(current) ~= "number" or type(amount) ~= "number" then
            return nil
        end
        holder[key] = current + amount
    elseif kind == "remove" then
        if key == nil or holder[key] == nil or type(key) ~= "string" then
            return nil
        end
        holder[key] = nil
    elseif kind == "insert" then
        if change.key == nil or holder[1] ~= nil or holder[change.key] ~= nil then
            return nil
        end
        holder[change.key] = change.value
    elseif kind == "append" then
        if next(holder) ~= nil and holder[1] == nil then
            return nil
        end
        holder[#holder + 1] = change.value
    elseif kind == "pop" then
        if holder[1] == nil then
            return nil
        end
        holder[#holder] = nil
    end
    -- The root is a table of named fields, the shape of every slice of the property.
    return (root :: unknown) :: { [string]: unknown }
end

return applyChange
