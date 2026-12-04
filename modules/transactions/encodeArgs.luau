-- The arguments of a step as the zone `tx` stores them: a copy where every string that is not
-- valid UTF-8 is a buffer, which a data store keeps as base64 (`serializers.bytes` stores binary
-- data the same way). A data store refuses such a string, so a step that carried the bytes of a
-- file as is could never be prepared (every prepare failed: `PrepareFailed`). `decodeArgs` turns
-- the buffers back into strings. Pure; tables are copied, never changed in place.
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function encodeArgs(value: unknown): unknown
    if type(value) == "string" then
        return if utf8.len(value) == nil then buffer.fromstring(value) else value
    end
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = encodeArgs(item)
    end
    return copy
end

return encodeArgs
