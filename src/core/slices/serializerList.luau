-- The serializer list of a slice from its `serializer` field (S4, design 30.2): nothing is the empty list (a
-- slice stored as it is, serializer version 0), one serializer is a list of one (version 1), and a list is
-- kept in its order, the position of an entry being its version. Raises on anything else, naming
-- the slice: a declaration that cannot work never reaches a load (design 30.6).
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")

-- The entry, if the value is one: a table with a `serialize` and a `deserialize` function.
local function asSerializer(value: unknown): SliceTypes.Serializer?
    local fields = asTable(value)
    if fields == nil or type(fields.serialize) ~= "function" or type(fields.deserialize) ~= "function" then
        return nil
    end
    -- Both fields are functions, checked above: Luau narrows to `function` and cannot narrow to a
    -- signature, and a serializer's functions take and give values of unknown shape.
    return (fields :: any) :: SliceTypes.Serializer
end

local function serializerList(key: string, serializer: unknown): { SliceTypes.Serializer }
    if serializer == nil then
        return {}
    end
    local one = asSerializer(serializer)
    if one ~= nil then
        return { one }
    end
    local entries: { SliceTypes.Serializer } = {}
    local count = 0
    local fields = asTable(serializer)
    if fields ~= nil then
        for position, value in fields do
            local entry = asSerializer(value)
            if type(position) ~= "number" or entry == nil then
                count = -1
                break
            end
            entries[position] = entry
            count += 1
        end
    end
    -- A list with a hole has fewer entries in sequence than in the table.
    if count <= 0 or #entries ~= count then
        error(
            `the serializer of slice "{key}" is neither one serializer nor a list of them: give a table with serialize and deserialize, or a list of such tables, oldest first`,
            0
        )
    end
    return entries
end

return serializerList
