-- Saves a session as one step of a creation or a deletion (N8) and waits for the outcome: nil when
-- the write landed, or the reason the step cannot go on. The next step must never run on a write
-- that may not have landed, so `Unknown` stops it as `Failed` does.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")

local function saveStep(context: SessionTypes.Context, session: SessionTypes.Session): PlayerDataTypes.Reason?
    local lane = session.lane
    if lane == nil or session.state ~= "Held" or context.held[session.id] ~= session then
        return "NotLoaded"
    end
    local outcome = lane.ask("save").await().outcome
    if outcome == "Saved" then
        return nil
    elseif outcome == "Failed" then
        return "SaveFailed"
    elseif outcome == "Unknown" then
        return "SaveUnknown"
    end
    return "NotOwned"
end

return saveStep
