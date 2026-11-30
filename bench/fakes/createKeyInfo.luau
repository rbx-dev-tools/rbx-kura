-- The DataStoreKeyInfo of one version of a key.
local DataStoreTypes = require("./DataStoreTypes")

local function createKeyInfo(
    version: string,
    createdMs: number,
    updatedMs: number,
    userIds: { number },
    metadata: { [string]: unknown }
): DataStoreTypes.KeyInfo
    return {
        Version = version,
        CreatedTime = createdMs,
        UpdatedTime = updatedMs,
        GetUserIds = function(_self: DataStoreTypes.KeyInfo): { number }
            return table.clone(userIds)
        end,
        GetMetadata = function(_self: DataStoreTypes.KeyInfo): { [string]: unknown }
            return table.clone(metadata)
        end,
    }
end

return createKeyInfo
