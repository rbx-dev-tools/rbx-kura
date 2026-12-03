-- What a game writes to tell a player why a call failed (requirement A13): one branch per reason
-- of `KuraTypes.Reason`, ended by `exhaustiveMatch`. It analyses clean under both solvers,
-- and `lune run analyze` checks that the same file with any one branch removed does not: a
-- reason added to the union and to no match is an error of the game's analysis, not a blank
-- message in production.
--
-- Each branch is one line `if reason == "..." then` or `elseif reason == "..." then` followed by
-- its one line of body: the analysis script removes them two lines at a time.
local KuraTypes = require("../../src/KuraTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function explain(result: KuraTypes.Result<number>): string
    if result.ok then
        return `done: {result.value}`
    end
    -- The match is on the reason, never on the table: the old solver narrows a tag only.
    local reason: KuraTypes.Reason = result.reason
    if reason == "NotLoaded" then
        return "your data is not loaded yet"
    elseif reason == "Releasing" then
        return "your data is being saved"
    elseif reason == "Closing" then
        return "the server is closing"
    elseif reason == "Refused" then
        return "not allowed"
    elseif reason == "NotConfirmed" then
        return "trading is paused for a moment"
    elseif reason == "Busy" then
        return "a trade is in progress"
    elseif reason == "Closed" then
        return "this is closed for now"
    elseif reason == "Limited" then
        return "slow down"
    elseif reason == "Invalid" then
        return "that value is not accepted"
    elseif reason == "TooLarge" then
        return "too much to keep"
    elseif reason == "Duplicate" then
        return "already done"
    elseif reason == "SeveralRecords" then
        return "one player at a time"
    elseif reason == "Raised" then
        return "something broke"
    elseif reason == "Yielded" then
        return "something waited where it must not"
    elseif reason == "UnknownOperation" then
        return "this version does not know that action"
    elseif reason == "Cancelled" then
        return "the load was cancelled"
    elseif reason == "Timeout" then
        return "the load took too long"
    elseif reason == "Corrupt" then
        return "your data cannot be read"
    elseif reason == "MissingField" then
        return "your data lacks something this version needs"
    elseif reason == "NewerData" then
        return "your data comes from a newer version"
    elseif reason == "MigrationFailed" then
        return "your data could not be updated"
    elseif reason == "UnknownKeys" then
        return "your data holds something this version does not know"
    elseif reason == "Erased" then
        return "your data was erased"
    elseif reason == "OtherMode" then
        return "your data is kept by another part of the game"
    elseif reason == "SaveFailed" then
        return "the trip was cancelled, try again"
    elseif reason == "SaveUnknown" then
        return "the trip was cancelled, your data is being checked"
    elseif reason == "NotOwned" then
        return "your data is open on another server"
    elseif reason == "SendFailed" then
        return "the trip failed, you stay here"
    elseif reason == "ReloadFailed" then
        return "the trip failed and your data could not be loaded again"
    elseif reason == "Unresolved" then
        return "your data is not settled yet"
    elseif reason == "SameRecord" then
        return "you cannot send to yourself"
    elseif reason == "NoTarget" then
        return "nobody to send to"
    elseif reason == "OutboxFull" then
        return "too many gifts on their way"
    elseif reason == "SessionEnded" then
        return "you left before it arrived"
    elseif reason == "AlreadyDropped" then
        return "already on the ground"
    elseif reason == "NotOnGround" then
        return "no longer on the ground"
    elseif reason == "Withdrawn" then
        return "you took it back"
    elseif reason == "TooLate" then
        return "it is already on its way"
    elseif reason == "TooOld" then
        return "support will look at it"
    elseif reason == "OnHold" then
        return "your account is under review"
    elseif reason == "NotGranted" then
        return "no such purchase"
    elseif reason == "Aborted" then
        return "the trade did not happen"
    elseif reason == "PluginFailed" then
        return "something went wrong, try again later"
    elseif reason == "NotReserved" then
        return "the trade could not be completed"
    elseif reason == "Held" then
        return "your data is open on another server"
    elseif reason == "Left" then
        return "you left before your data was loaded"
    elseif reason == "ReadFailed" then
        return "that profile could not be read, try again later"
    elseif reason == "WrongKind" then
        return "that belongs to another save"
    elseif reason == "NotListed" then
        return "that save does not exist"
    elseif reason == "TooMany" then
        return "you have as many saves as you can"
    end
    return exhaustiveMatch(reason)
end

return explain
