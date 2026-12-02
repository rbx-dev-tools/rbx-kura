-- What a stored record spends on the library and what on the game, with the length a data store
-- counts against the 4 MiB of a key: the length of the value's JSON (requirements, section 0).
-- `encode` is the JSON encoder of the services (`bench/fakes/encodeRobloxJson` emulates
-- HttpService:JSONEncode). Pure.
--
-- The game's part is its slices: every entry of the data field that is not a library key, with its
-- name and its comma. The rest is the overhead, broken down into parts: each top-level field, each
-- field of the metadata field, each library key inside the data field, each with its name, colon
-- and comma. What no part holds (braces, the names `data` and `meta`) is `structure`.
local OverheadTypes = require("./OverheadTypes")
local asTable = require("../../src/libraries/asTable")

-- The bytes of `"name":value` and the comma that separates it from the next field.
local function fieldBytes(name: string, value: unknown, encode: (value: unknown) -> string): number
    return #encode(name) + 1 + #encode(value) + 1
end

local function measureRecord(
    value: unknown,
    layout: OverheadTypes.Layout,
    case: OverheadTypes.CaseName,
    encode: (value: unknown) -> string
): OverheadTypes.Measure
    local record = asTable(value)
    if record == nil then
        error("measureRecord: the value is not a record", 0)
    end
    local total = #encode(record)
    local parts: { OverheadTypes.Part } = {}
    local game = 0
    local data: { [unknown]: unknown } = asTable(record[layout.dataField]) or {}
    local gameOnly: { [unknown]: unknown } = {}
    for key, slice in data do
        if type(key) == "string" and layout.libraryKeys[key] then
            local bytes = fieldBytes(key, slice, encode)
            table.insert(parts, { path = `{layout.dataField}.{key}`, bytes = bytes })
        else
            gameOnly[key] = slice
        end
    end
    if next(gameOnly) ~= nil then
        -- The braces of the data field are structure; a comma between two slices is the game's.
        game = #encode(gameOnly) - 2
    end
    for key, field in record do
        if type(key) ~= "string" or key == layout.dataField then
            continue
        end
        local meta = if key == layout.metaField then asTable(field) else nil
        if meta == nil then
            table.insert(parts, { path = key, bytes = fieldBytes(key, field, encode) })
            continue
        end
        for name, zone in meta do
            if type(name) == "string" then
                table.insert(parts, { path = `{key}.{name}`, bytes = fieldBytes(name, zone, encode) })
            end
        end
    end
    table.sort(parts, function(a: OverheadTypes.Part, b: OverheadTypes.Part): boolean
        if a.bytes ~= b.bytes then
            return a.bytes > b.bytes
        end
        return a.path < b.path
    end)
    local inParts = 0
    for _, part in parts do
        inParts += part.bytes
    end
    local overhead = total - game
    return {
        library = layout.library,
        case = case,
        total = total,
        game = game,
        overhead = overhead,
        parts = parts,
        structure = overhead - inParts,
    }
end

return measureRecord
