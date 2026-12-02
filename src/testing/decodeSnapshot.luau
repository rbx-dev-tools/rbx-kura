-- A stored form as a snapshot file holds it, back to what a data store held (design 30.8): every
-- table whose one field is `"$buffer"` with a base64 text becomes that buffer (`encodeSnapshot`).
-- A `"$buffer"` field that is not base64 is left as it is, and the serializer decides what it makes of it.
local TestingFormat = require("./TestingFormat")
local asTable = require("../libraries/asTable")
local decodeBase64 = require("../libraries/decodeBase64")

local function decodeSnapshot(value: unknown): unknown
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local text = fields[TestingFormat.BUFFER_KEY]
    if type(text) == "string" and next(fields, (next(fields))) == nil then
        local bytes = decodeBase64(text)
        if bytes ~= nil then
            return bytes
        end
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = decodeSnapshot(item)
    end
    return copy
end

return decodeSnapshot
