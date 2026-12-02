-- What the service's key info gives of a key (requirement A31, design 32.2): its times in seconds
-- on the clock of the data store service, never a server's, and copies of the user ids and the
-- metadata it carries. Nil when there is no key info, or when it lacks one of the two stamps.
local RecordTypes = require("./RecordTypes")
local ServiceTypes = require("../services/ServiceTypes")

local function readKeyFacts(info: ServiceTypes.KeyInfo?): RecordTypes.KeyFacts?
    if info == nil then
        return nil
    end
    local created: unknown, updated: unknown = info.CreatedTime, info.UpdatedTime
    if type(created) ~= "number" or type(updated) ~= "number" then
        return nil
    end
    return {
        created = created / 1000,
        updated = updated / 1000,
        userIds = table.clone(info:GetUserIds()),
        metadata = table.clone(info:GetMetadata()),
    }
end

return readKeyFacts
