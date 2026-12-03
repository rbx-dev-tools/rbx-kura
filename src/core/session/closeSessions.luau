-- The BindToClose callback (design 7.7, requirement E4). Marks the server closing, for good:
-- loads and moves of value are refused from here. Tells the game (`signals.closing`), the plug-ins and answers the callers of
-- `waitForLoadAsync` with `Closing` (A23), then releases every held session, all at once, each through
-- its lane, then waits for every session to end, including the releases that were already in
-- flight when the shutdown began and the loads still running, then for the writes a session sends
-- after it ended (`context.trailing`).
--
-- It waits on the sessions themselves and sets no deadline of its own: every release and every
-- load cuts its calls and its waits to what `CLOSE_BUDGET_SECONDS` leaves, so each session ends
-- in time by itself and this function never returns while one of them is still on its way.
--
-- It waits with `tasks.wait`, looking at the sessions every `CLOSE_POLL_SECONDS`, and parks on
-- no gate (requirement E12): the thread `BindToClose` called is only ever resumed by the engine,
-- from its own wait, so the engine sees the callback return and closes the server at once.
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local answerLoadWaits = require("./answerLoadWaits")
local closePlugins = require("./closePlugins")
local readStamp = require("../../libraries/readStamp")
local startRelease = require("./startRelease")

local function closeSessions(context: SessionTypes.Context)
    if not context.closing then
        context.closing = true
        context.closeStart = readStamp(context.services.clocks)
        -- The game hears it first, at once, before anything yields: it stops starting new work
        -- (a shop, a trade) that its calls would now refuse (E4, design 32.1).
        context.signals.closing.fire()
        closePlugins(context)
        -- No record is loaded from here: every caller of `waitForLoadAsync` is answered now (A23).
        local waiting: { SessionTypes.Id } = {}
        for id in context.loadWaits do
            table.insert(waiting, id)
        end
        for _, id in waiting do
            answerLoadWaits(context, id, { ok = false, reason = "Closing" }, nil)
        end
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
            -- Held, or in a teleport: a session that loads or releases already ends by itself.
            startRelease(context, session, "Shutdown")
        end
    end
    local function settled(): boolean
        -- A session can end before its last write: the release that follows the write of a
        -- teleport in the lane, and the removal of that teleport's mark (`dropHandoff`).
        if context.trailing > 0 then
            return false
        end
        for _, ended in ends do
            if not ended.isOpen() then
                return false
            end
        end
        return true
    end
    while not settled() do
        context.services.tasks.wait(SessionFormat.CLOSE_POLL_SECONDS)
    end
end

return closeSessions
