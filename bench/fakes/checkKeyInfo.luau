-- Refuses, as the service does, a write whose user ids or metadata are over the limits of a key
-- (DataStoreFormat: 4 user ids; metadata whose JSON takes 300 bytes or more, as run gh-48810381598
-- measured: 299 accepted, 300 refused). Raised at the service, before anything is stored.
local DataStoreFormat = require("./DataStoreFormat")
local encodeRobloxJson = require("./encodeRobloxJson")

local function checkKeyInfo(userIds: { number }?, metadata: { [string]: unknown }?)
    if userIds ~= nil and #userIds > DataStoreFormat.USER_IDS_PER_KEY then
        error(DataStoreFormat.ERROR_USER_IDS, 0)
    end
    if metadata ~= nil and next(metadata) ~= nil and #encodeRobloxJson(metadata) >= DataStoreFormat.METADATA_BYTES then
        error(DataStoreFormat.ERROR_METADATA_SIZE, 0)
    end
end

return checkKeyInfo
