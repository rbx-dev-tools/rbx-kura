-- Arms the next periodic save of one session, which is also the renewal of its lease (design
-- 7.4, requirement E3). Called after every save and once at the load, it sets one timer for the
-- deadline the last save left in `session.due`: a period after the last send, or the next step of
-- `SAVE_RETRY_SECONDS` after a failure, whoever asked for the save that failed.
--
-- Each session has its own deadline: there is no rotation over the profiles, so many departures
-- cannot delay the players who stay. A profile with nothing changed still writes, because the
-- counter it raises is its sign of life.
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")

local function scheduleSaves(context: SessionTypes.Context, session: SessionTypes.Session)
    local cancel = session.cancelSaveTimer
    if cancel ~= nil then
        session.cancelSaveTimer = nil
        cancel()
    end
    if session.state ~= "Held" then
        return
    end
    local services = context.services
    local due = session.due
    local left = due.after - elapsedSince(due.from, services.clocks)
    session.cancelSaveTimer = services.tasks.delay(math.max(left, 0), function()
        session.cancelSaveTimer = nil
        local lane = session.lane
        -- A save in flight arms the next one when it ends.
        if session.state == "Held" and lane ~= nil and not lane.busy() then
            session.renewing = true
            lane.ask("save")
        end
    end)
end

return scheduleSaves
