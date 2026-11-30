-- The size of a storable value once encoded as JSON, in bytes, computed with no service: what
-- measureBytes falls back to when it is given no JSON encoder (a memory world). In Roblox the
-- size comes from HttpService:JSONEncode itself.
-- A quote or a backslash counts one more byte for its escape, a control character five more. A
-- buffer counts as its bytes in base64 (LibraryFormat). If Roblox compresses a buffer only when the
-- frame is shorter (docs/values.md), the compressed form is at most one byte longer than this.
-- Call it on a storable value.
local LibraryFormat = require("./LibraryFormat")
local asTable = require("./asTable")

local BUFFER_OVERHEAD = #LibraryFormat.BUFFER_JSON_PREFIX + #LibraryFormat.BUFFER_JSON_SUFFIX

local function stringBytes(text: string): number
    local _, escaped = string.gsub(text, '["]', "")
    local _, controls = string.gsub(text, "%c", "")
    return #text + 2 + escaped + 5 * controls
end

local function estimateBytes(value: unknown): number
    local fields = asTable(value)
    if fields ~= nil then
        local bytes, count = 2, 0
        local isArray = #fields > 0
        for key, item in fields do
            count += 1
            bytes += estimateBytes(item)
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

return estimateBytes
