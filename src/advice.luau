-- `Kura.advice(reason)` (requirement A13): what a game does about a refusal, so a game does not
-- sort the reasons itself. A reason added to the union and to no branch is an error of the
-- analysis, under both solvers. Pure, never yields.
local ResultTypes = require("./ResultTypes")
local exhaustiveMatch = require("./libraries/exhaustiveMatch")

local function advice(reason: ResultTypes.Reason): ResultTypes.Advice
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

return advice
