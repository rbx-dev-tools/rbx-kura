-- The codec list of a slice from its `codec` field (S4, design 30.2): nothing is the empty list (a
-- slice stored as it is, codec version 0), one codec is a list of one (version 1), and a list is
-- kept in its order, the position of an entry being its version. Raises on anything else, naming
-- the slice: a declaration that cannot work never reaches a load (design 30.6).
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")

-- The entry, if the value is one: a table with an `encode` and a `decode` function.
local function asCodec(value: unknown): SliceTypes.Codec?
    local fields = asTable(value)
    if fields == nil or type(fields.encode) ~= "function" or type(fields.decode) ~= "function" then
        return nil
    end
    -- Both fields are functions, checked above: Luau narrows to `function` and cannot narrow to a
    -- signature, and a codec's functions take and give values of unknown shape.
    return (fields :: any) :: SliceTypes.Codec
end

local function codecList(key: string, codec: unknown): { SliceTypes.Codec }
    if codec == nil then
        return {}
    end
    local one = asCodec(codec)
    if one ~= nil then
        return { one }
    end
    local entries: { SliceTypes.Codec } = {}
    local count = 0
    local fields = asTable(codec)
    if fields ~= nil then
        for position, value in fields do
            local entry = asCodec(value)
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
            `the codec of slice "{key}" is neither one codec nor a list of them: give a table with encode and decode, or a list of such tables, oldest first`,
            0
        )
    end
    return entries
end

return codecList
