-- The key and the test place from the environment, or the names of the variables that are missing.
-- An id that is not a number is treated as missing: it would end up in a URL.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")

local function readCredentials(env: { [string]: string? }): (CloudTypes.Credentials?, { string })
    local missing: { string } = {}
    local key = env[CloudFormat.ENV_KEY]
    local universeId = env[CloudFormat.ENV_UNIVERSE]
    local placeId = env[CloudFormat.ENV_PLACE]
    if key == nil or key == "" then
        table.insert(missing, CloudFormat.ENV_KEY)
    end
    if universeId == nil or string.match(universeId, "^%d+$") == nil then
        table.insert(missing, CloudFormat.ENV_UNIVERSE)
    end
    if placeId == nil or string.match(placeId, "^%d+$") == nil then
        table.insert(missing, CloudFormat.ENV_PLACE)
    end
    if key == nil or universeId == nil or placeId == nil or #missing > 0 then
        return nil, missing
    end
    return { key = key, universeId = universeId, placeId = placeId }, missing
end

return readCredentials
