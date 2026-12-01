-- Asks for a save of every record this server holds, each through its lane, at once and in the
-- order of the record names. A save asked for here never waits for the request budget (design
-- 23.4): it is counted, not held back. Returns how many were asked for.
local SessionTypes = require("./SessionTypes")

local function saveHeldSessions(context: SessionTypes.Context): number
    local paths: { string } = {}
    for path in context.sessions do
        table.insert(paths, path)
    end
    table.sort(paths)
    local asked = 0
    for _, path in paths do
        local session = context.sessions[path]
        local lane = if session ~= nil then session.lane else nil
        if session ~= nil and lane ~= nil and session.state == "Held" then
            lane.ask("save")
            asked += 1
        end
    end
    return asked
end

return saveHeldSessions
