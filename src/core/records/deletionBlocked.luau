-- Whether a record held here must not be deleted now (N8): its zones in memory hold value on its
-- way (`inFlight`), or a plug-in reserves one of its slices, as a transaction does from its
-- prepare until its steps are in memory (`changeRefusal`).
local SessionTypes = require("../session/SessionTypes")
local changeRefusal = require("../session/changeRefusal")
local inFlight = require("./inFlight")

local function deletionBlocked(context: SessionTypes.Context, session: SessionTypes.Session): boolean
    if inFlight(session.zones) then
        return true
    end
    for key in session.data do
        if changeRefusal(context, session, key, nil) ~= nil then
            return true
        end
    end
    return false
end

return deletionBlocked
