-- A copy of a value where every string that is not valid UTF-8 is a buffer of the same bytes. A
-- data store refuses such a string and keeps a buffer (as base64, the way `serializers.bytes`
-- stores binary data), so the copy can be written where the value could not. Used for the
-- arguments of the steps a transaction stores, which may carry the bytes of a file, and for the
-- raw value a quarantine copy keeps, which `JSONDecode` may have read with such bytes. A key is
-- copied as it is. Pure; tables are copied, never changed in place.
local asTable = require("./asTable")

local function storableBytes(value: unknown): unknown
    if type(value) == "string" then
        return if utf8.len(value) == nil then buffer.fromstring(value) else value
    end
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = storableBytes(item)
    end
    return copy
end

return storableBytes
