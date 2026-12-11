-- One write of a value with the given user ids and metadata, through SetAsync or UpdateAsync, then
-- what the key holds, read without the cache: whether the call was refused (and the first line of
-- why), whether anything was stored, and the user ids and metadata the key info reports.
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreTypes = require("../../fakes/DataStoreTypes")
local KeyInfoTypes = require("./KeyInfoTypes")
local firstLine = require("../strings/firstLine")

local function tryWrite(
    harness: ConformanceTypes.Harness,
    store: DataStoreTypes.DataStore,
    route: KeyInfoTypes.Route,
    key: string,
    userIds: { number }?,
    metadata: { [string]: unknown }?
): KeyInfoTypes.Outcome
    local accepted, problem = pcall(function()
        if route == "SetAsync" then
            store:SetAsync(key, { n = 1 }, userIds, if metadata then harness.setOptions(metadata) else nil)
        else
            store:UpdateAsync(key, function()
                return { n = 1 }, userIds, metadata
            end)
        end
    end)
    local value, info = store:GetAsync(key, harness.getOptions(false))
    return {
        accepted = accepted,
        problem = if accepted then "" else firstLine(problem),
        stored = value ~= nil,
        userIds = if info then info:GetUserIds() else {},
        metadata = if info then info:GetMetadata() else {},
    }
end

return tryWrite
