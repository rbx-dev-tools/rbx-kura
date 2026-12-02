-- Reasons page: what a game does about each reason. A reason added to the library, and to no
-- branch here, is an error of the analysis.

--- page
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)

-- "retry": try again in a moment. "tell": tell the player. "ignore": nothing to do.
-- "fix": a bug of the game. "operator": a person must look, and the data stays as it is.
type Advice = "retry" | "tell" | "ignore" | "fix" | "operator"

-- Called after the last case: its argument is `never` once every case is handled, so a reason
-- added to the union and to no branch is an error of the analysis, under both solvers.
local function exhaustiveMatch(value: never): never
    error(`no case for {tostring(value)}`)
end

local function adviceFor(reason: Kura.Reason): Advice
    if reason == "NotLoaded" or reason == "NotConfirmed" or reason == "Busy" then
        return "retry"
    elseif reason == "SaveFailed" or reason == "Held" or reason == "Unresolved" then
        return "retry"
    elseif reason == "ReadFailed" then
        return "retry"
    elseif reason == "Refused" or reason == "Closed" or reason == "Limited" then
        return "tell"
    elseif reason == "Timeout" or reason == "NewerData" or reason == "Erased" then
        return "tell"
    elseif reason == "SendFailed" or reason == "SameRecord" or reason == "OutboxFull" then
        return "tell"
    elseif reason == "SessionEnded" or reason == "NotOnGround" or reason == "Aborted" then
        return "tell"
    elseif reason == "NotListed" or reason == "TooMany" then
        return "tell"
    elseif reason == "TooLate" or reason == "OnHold" then
        return "tell"
    elseif reason == "Releasing" or reason == "Closing" or reason == "Cancelled" or reason == "Left" then
        return "ignore"
    elseif reason == "SaveUnknown" or reason == "NotOwned" or reason == "ReloadFailed" then
        return "ignore"
    elseif reason == "Duplicate" or reason == "AlreadyDropped" then
        return "ignore"
    elseif reason == "Withdrawn" then
        return "ignore"
    elseif reason == "Invalid" or reason == "TooLarge" or reason == "SeveralRecords" then
        return "fix"
    elseif reason == "Raised" or reason == "Yielded" or reason == "UnknownOperation" then
        return "fix"
    elseif reason == "PluginFailed" or reason == "NotReserved" or reason == "NoTarget" then
        return "fix"
    elseif reason == "OtherMode" or reason == "WrongKind" then
        return "fix"
    elseif reason == "NotGranted" or reason == "TooOld" then
        return "operator"
    elseif reason == "Corrupt" or reason == "MigrationFailed" or reason == "UnknownKeys" then
        return "operator"
    end
    return exhaustiveMatch(reason)
end
--- end

return adviceFor
