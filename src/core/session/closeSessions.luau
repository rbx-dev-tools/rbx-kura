-- The BindToClose callback (design 7.7, requirement E4). Marks the server closing, for good:
-- loads and value exits are refused from here. Tells the plug-ins, then releases every held
-- session, all at once, each through its lane, then waits for every session to end, including the
-- releases that were already in flight when the shutdown began and the loads still running.
--
-- It waits on the sessions themselves and sets no timer of its own: every release and every load
-- cuts its calls and its waits to what `CLOSE_BUDGET_SECONDS` leaves, so each session ends in
-- time by itself and this function never returns while one of them is still on its way.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("./SessionTypes")
local closePlugins = require("./closePlugins")
local readStamp = require("../../libraries/readStamp")
local startRelease = require("./startRelease")

local function closeSessions(context: SessionTypes.Context)
    if not context.closing then
        context.closing = true
        context.closeStart = readStamp(context.services.clocks)
        closePlugins(context)
    end
    local paths: { string } = {}
    for path in context.sessions do
        table.insert(paths, path)
    end
    table.sort(paths)
    local ends: { LibraryTypes.Gate<string> } = {}
    for _, path in paths do
        local session = context.sessions[path]
        if session ~= nil then
            table.insert(ends, session.ended)
            if session.state == "Held" then
                startRelease(context, session, "Saved")
            end
        end
    end
    for _, ended in ends do
        ended.await()
    end
end

return closeSessions
