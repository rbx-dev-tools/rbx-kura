-- The user ids and the metadata a transform must return with its value: those the key already
-- has, because a transform that returns the value alone clears both (design 4.1). The first write
-- of a player record sets its user id.
local ServiceTypes = require("../services/ServiceTypes")

local function carryKeyInfo(info: ServiceTypes.KeyInfo?, userId: number?): ({ number }, { [string]: unknown })
    local userIds: { number } = if info then info:GetUserIds() else {}
    local metadata: { [string]: unknown } = if info then info:GetMetadata() else {}
    if #userIds == 0 and userId ~= nil then
        userIds = { userId }
    end
    return userIds, metadata
end

return carryKeyInfo
