-- The size a data store counts against the limit of a value: the length of the value as
-- HttpService:JSONEncode writes it (docs/values.md), or nil for a value the encoder refuses, such
-- as a string that is not UTF-8, which the service does not store.
local encodeRobloxJson = require("./encodeRobloxJson")
local traceProblem = require("../../src/libraries/traceProblem")

local function storedSize(value: unknown): number?
    local encoded, json = xpcall(encodeRobloxJson, traceProblem, value)
    return if encoded then #json else nil
end

return storedSize
