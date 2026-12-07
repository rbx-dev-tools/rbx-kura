-- Arms the next periodic save of one session, which is also the renewal of its lease (design
-- 7.4, requirement E3). Called after every save and once at the load, it sets one timer for the
-- deadline the last save left in `session.due`: a period after the last send, or the next step of
-- `SAVE_RETRY_SECONDS` after a failure, whoever asked for the save that failed.
--
-- Each session has its own deadline: there is no rotation over the profiles, so many departures
-- cannot delay the players who stay. A profile with nothing changed still writes, because the
-- counter it raises is its sign of life.
--
-- At its deadline a save first asks the request budget (design 23.4). While the budget is low, a
-- save that can wait is armed again for the time the budget names, never past what the lease
-- allows (`saveClass`): a renewal is stretched, not skipped, and a low budget is looked at again
-- after a wait, never in a loop. A deferral is also when the server checks again whether it holds
-- more records than its budget renews (`warnCapacity`).
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")
local saveClass = require("./saveClass")
local warnCapacity = require("./warnCapacity")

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

    local arm: (seconds: number) -> ()
    local function fire()
        session.cancelSaveTimer = nil
        local lane = session.lane
        -- A save in flight arms the next one when it ends.
        if session.state ~= "Held" or lane == nil or lane.busy() then
            return
        end
        local wait = context.budget.waitFor(saveClass(context, session))
        if wait > 0 then
            services.report.count("budget.deferred", 1)
            -- Players leave: a server that could renew its records may no longer (warnCapacity).
            warnCapacity(context)
            local stretch = context.times.stretch - elapsedSince(due.from, services.clocks)
            arm(math.min(wait, stretch))
        else
            lane.ask("renew")
        end
    end
    function arm(seconds: number)
        session.cancelSaveTimer = services.tasks.delay(math.max(seconds, 0), fire)
    end
    arm(due.after - elapsedSince(due.from, services.clocks))
end

return scheduleSaves
