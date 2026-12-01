-- Whether a player whose TeleportInitFailed gave this result is still on this server (E9). Every
-- failure keeps them here, except `IsTeleporting`: an earlier teleport of the player is still
-- under way, and the record stays released for its destination. `Success` is no failure, and
-- never sends a player back.
local ServiceTypes = require("../services/ServiceTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function teleportKeepsPlayer(result: ServiceTypes.TeleportResult): boolean
    if result == "IsTeleporting" or result == "Success" then
        return false
    elseif
        result == "Failure"
        or result == "GameNotFound"
        or result == "GameEnded"
        or result == "GameFull"
        or result == "Unauthorized"
        or result == "Flooded"
    then
        return true
    end
    return exhaustiveMatch(result)
end

return teleportKeepsPlayer
