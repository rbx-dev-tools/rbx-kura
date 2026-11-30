-- HttpService:JSONDecode as the fakes emulate it in Lune: JSON text to a value, every object that
-- HttpService:JSONEncode wrote for a buffer turned back into that buffer, from `base64` or from the
-- zstd frame in `zbase64`.
local asTable = require("../../src/libraries/asTable")
local decodeBase64 = require("./decodeBase64")
local serde = require("@lune/serde")

local function revive(value: unknown): unknown
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    if fields.t == "buffer" then
        if type(fields.base64) == "string" then
            return decodeBase64(fields.base64)
        elseif type(fields.zbase64) == "string" then
            local frame = buffer.tostring(decodeBase64(fields.zbase64))
            return buffer.fromstring(serde.decompress("zstd", frame))
        end
    end
    for key, item in fields do
        fields[key] = revive(item)
    end
    return fields
end

local function decodeRobloxJson(text: string): unknown
    return revive(serde.decode("json", text))
end

return decodeRobloxJson
