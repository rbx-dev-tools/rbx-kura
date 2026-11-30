-- The periodic save of one session, which is also the renewal of its lease (design 7.4,
-- requirement E3). Each session has its own deadline, counted from its last send: there is no
-- rotation over the profiles, so many departures cannot delay the players who stay. A profile
-- with nothing changed still writes, because the counter it raises is its sign of life. After a
-- failure the next attempt follows `SAVE_RETRY_SECONDS` instead of waiting a full period.
local SessionTypes = require("./SessionTypes")
local elapsedSince = require("../../libraries/elapsedSince")

local function scheduleSaves(context: SessionTypes.Context, session: SessionTypes.Session)
    local services = context.services
    services.tasks.spawn(function()
        while session.state == "Held" do
            local due = session.due
            local left = due.after - elapsedSince(due.from, services.clocks)
            if left > 0 then
                services.tasks.wait(left)
            else
                local lane = session.lane
                if lane == nil then
                    break
                end
                lane.ask("save").await()
            end
        end
    end)
end

return scheduleSaves
