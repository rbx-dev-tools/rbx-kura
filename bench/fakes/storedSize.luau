-- The size of a value as the DataStore service counts it: the length of the text
-- HttpService:JSONEncode writes it (docs/values.md), or nil for a value the encoder refuses, such
-- as a string that is not UTF-8, which the service does not store.
local encodeRobloxJson = require("./encodeRobloxJson")
local safeCall = require("../../src/libraries/safeCall")

local function storedSize(value: unknown): number?
    local failure, encoded = safeCall(encodeRobloxJson, value)
    return if failure == nil then #encoded else nil
end

return storedSize
