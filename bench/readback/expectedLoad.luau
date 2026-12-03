-- What a load must read back of a slice the game left as `left` (requirements A2, S2): the value
-- the game wrote, through the migration step of the build that loads it when the run declares
-- one, then with the fields the default adds that the value lacks: the top-level fields only, or
-- every level with `reconcile`. Written from the requirement, apart from the core's own fill, so
-- the property catches a fill that adds more than the requirement allows.
local ReadBackFormat = require("./ReadBackFormat")
local ReadBackTypes = require("./ReadBackTypes")
local asTable = require("../../src/libraries/asTable")
local deepCopy = require("../../src/libraries/deepCopy")

local function filled(value: unknown, default: unknown, deep: boolean): unknown
    local fields, shape = asTable(value), asTable(default)
    if fields == nil or shape == nil or shape[1] ~= nil or fields[1] ~= nil then
        return value
    end
    local result: { [unknown]: unknown } = table.clone(fields)
    for key, part in shape do
        if type(key) ~= "string" then
            continue
        elseif result[key] == nil then
            result[key] = deepCopy(part)
        elseif deep then
            result[key] = filled(result[key], part, true)
        end
    end
    return result
end

local function expectedLoad(left: unknown, shape: ReadBackTypes.SliceShape): unknown
    local value = deepCopy(left)
    local fields = asTable(value)
    if shape.migrated and fields ~= nil then
        fields[ReadBackFormat.MIGRATED_FIELD] = ReadBackFormat.MIGRATED_VALUE
    end
    return filled(value, shape.default, shape.reconcile)
end

return expectedLoad
