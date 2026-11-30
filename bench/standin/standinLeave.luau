-- Takes a session of the stand-in out of the tables, once: nothing finds it held any more.
-- Returns whether this call ended it.
local StandinTypes = require("./StandinTypes")

local function standinLeave(context: StandinTypes.Context, memory: StandinTypes.Memory): boolean
    if memory.state == "Ended" then
        return false
    end
    memory.state = "Ended"
    context.sessions[memory.session.sessionId] = nil
    if context.byRecord[memory.session.record] == memory then
        context.byRecord[memory.session.record] = nil
    end
    return true
end

return standinLeave
