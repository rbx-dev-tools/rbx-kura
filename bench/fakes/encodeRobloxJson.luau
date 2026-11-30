-- HttpService:JSONEncode as the fakes emulate it in Lune: the JSON of a storable value, a buffer
-- written as Roblox writes it (encodeBufferJson, zstd at DataStoreFormat.ZSTD_LEVEL). Its length
-- is the size the fake data store counts against the limit of a value. Keys come in no set order,
-- as in Roblox; the length does not depend on it.
local DataStoreFormat = require("./DataStoreFormat")
local asTable = require("../../src/libraries/asTable")
local compressZstd = require("./compressZstd")
local encodeBufferJson = require("./encodeBufferJson")
local serde = require("@lune/serde")

local function compress(bytes: buffer): buffer
    return compressZstd(bytes, DataStoreFormat.ZSTD_LEVEL)
end

local function encodeRobloxJson(value: unknown): string
    -- Most values hold no buffer: Lune encodes them in one call, and refuses the others.
    local plain, text = pcall(serde.encode, "json" :: "json", value)
    if plain then
        return text
    end
    local fields = asTable(value)
    if type(value) == "buffer" then
        return encodeBufferJson(value, compress)
    elseif fields == nil then
        return serde.encode("json", value)
    end
    local parts: { string } = {}
    if #fields > 0 or next(fields) == nil then
        for index = 1, #fields do
            parts[index] = encodeRobloxJson(fields[index])
        end
        return "[" .. table.concat(parts, ",") .. "]"
    end
    for key, item in fields do
        table.insert(parts, serde.encode("json", tostring(key)) .. ":" .. encodeRobloxJson(item))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

return encodeRobloxJson
