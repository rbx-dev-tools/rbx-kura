-- Where the record of an id stands on this server (requirement A29, design 32.1), from the session
-- this server has on its key, whatever its state: `context.sessions` holds it from the start of
-- its load to its end, where `context.held` holds it only from `loaded`. Never yields.
--
-- A session taken and not yet announced is still "Loading", in the phase "Resolving": the game
-- cannot read it before `loaded`. The two states of a teleport are one for the game. A session
-- that ended leaves no trace: the server keeps nothing per id once a session is over, so "None"
-- covers a record never loaded here, a released one and a load that stopped. `released` says how
-- a session ended, and `loadAsync` and `waitForLoad` why a load stopped.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local nameRecord = require("../naming/nameRecord")

local function recordState(
    context: SessionTypes.Context,
    id: SessionTypes.Id
): (PlayerDataTypes.RecordState, PlayerDataTypes.LoadPhase?)
    local name = nameRecord(context.naming, id, context.services.server.isStudio)
    local session = context.sessions[name.store .. "/" .. name.key]
    if session == nil then
        return "None", nil
    end
    local state: SessionTypes.State = session.state
    if state == "Loading" then
        return "Loading", session.loadPhase
    elseif state == "Held" then
        if context.held[id] == session then
            return "Held", nil
        end
        return "Loading", session.loadPhase
    elseif state == "Teleporting" or state == "Resolving" then
        return "Teleporting", nil
    elseif state == "Releasing" then
        return "Releasing", nil
    elseif state == "Ended" then
        return "None", nil
    end
    -- A state added to the protocol is an error of this match: exhaustiveMatch raises at run time.
    exhaustiveMatch(state)
    return "None", nil
end

return recordState
