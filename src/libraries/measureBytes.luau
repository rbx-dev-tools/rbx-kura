-- The size of a storable value once encoded as JSON, in bytes: what counts against the 4 MB of a
-- key. It is computed here, with no service, so the same figure is found in Roblox and in Lune.
-- A quote or a backslash counts one more byte for its escape, a control character five more. A
-- buffer counts as the object a data store writes for it, its bytes in base64 (LibraryFormat).
-- Call it on a storable value.
local LibraryFormat = require("./LibraryFormat")
local asTable = require("./asTable")

local BUFFER_OVERHEAD = #LibraryFormat.BUFFER_JSON_PREFIX + #LibraryFormat.BUFFER_JSON_SUFFIX

local function stringBytes(text: string): number
    local _, escaped = string.gsub(text, '["]', "")
    local _, controls = string.gsub(text, "%c", "")
    return #text + 2 + escaped + 5 * controls
end

local function measureBytes(value: unknown): number
    local fields = asTable(value)
    if fields ~= nil then
        local bytes, count = 2, 0
        local isArray = #fields > 0
        for key, item in fields do
            count += 1
            bytes += measureBytes(item)
            if not isArray and type(key) == "string" then
                bytes += stringBytes(key) + 1
            end
        end
        return bytes + math.max(count - 1, 0)
    elseif type(value) == "string" then
        return stringBytes(value)
    elseif type(value) == "number" then
        return #string.format("%.17g", value)
    elseif type(value) == "boolean" then
        return if value then 4 else 5
    elseif type(value) == "buffer" then
        return BUFFER_OVERHEAD + 4 * math.ceil(buffer.len(value) / 3)
    end
    return 4
end

return measureBytes
