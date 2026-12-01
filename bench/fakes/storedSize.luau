-- The size a data store counts against the limit of a value: the length of the value as
-- HttpService:JSONEncode writes it (docs/values.md), or nil for a value the encoder refuses, such
-- as a string that is not UTF-8, which the service does not store.
local encodeRobloxJson = require("./encodeRobloxJson")
local safeCall = require("../../src/libraries/safeCall")

local function storedSize(value: unknown): number?
    local encoded = safeCall(encodeRobloxJson, value)
    return if encoded.ok then #encoded.value else nil
end

return storedSize
