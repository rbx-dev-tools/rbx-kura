-- Narrows the name of an `Enum.TeleportResult` to the union of the port. A name this build does
-- not know is read as `Failure`: the teleport did not start, so the player stays, and loading
-- their record again costs at most a few writes, where leaving them with no session would cost
-- their play.
local ServiceTypes = require("./ServiceTypes")

local KNOWN: { [string]: ServiceTypes.TeleportResult } = {
    Success = "Success",
    Failure = "Failure",
    GameNotFound = "GameNotFound",
    GameEnded = "GameEnded",
    GameFull = "GameFull",
    Unauthorized = "Unauthorized",
    Flooded = "Flooded",
    IsTeleporting = "IsTeleporting",
}

local function readTeleportResult(name: unknown): ServiceTypes.TeleportResult
    return if type(name) == "string" and KNOWN[name] ~= nil then KNOWN[name] else "Failure"
end

return readTeleportResult
