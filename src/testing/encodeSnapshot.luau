-- A stored form as a snapshot file writes it (design 30.8): a copy in which every buffer (the
-- `bytes` and `compact` serializers) is `{ "$buffer": "<base64>" }`, since a JSON encoder outside
-- Roblox has no form for one. `decodeSnapshot` gives the buffers back, byte for byte.
local TestingFormat = require("./TestingFormat")
local asTable = require("../libraries/asTable")
local encodeBase64 = require("../libraries/encodeBase64")

local function encodeSnapshot(value: unknown): unknown
    if type(value) == "buffer" then
        return { [TestingFormat.BUFFER_KEY] = encodeBase64(value) }
    end
    local fields = asTable(value)
    if fields == nil then
        return value
    end
    local copy: { [unknown]: unknown } = {}
    for key, item in fields do
        copy[key] = encodeSnapshot(item)
    end
    return copy
end

return encodeSnapshot
