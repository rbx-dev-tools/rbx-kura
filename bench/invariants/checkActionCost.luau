-- A1 and E6: what the actions of one player cost the server.
--
-- A scenario brackets a run of ordinary actions (earns) between `spamStart` and `spamEnd`, each
-- with the number of data store requests the server had sent so far. The actions run in one
-- thread: if the clock moved between the two, an action yielded (A1), and if the count moved, an
-- ordinary action cost a request (E6).
--
-- A scenario brackets a burst of actions that write at once (deposits, gifts, trades) between
-- `burstStart` and `burstEnd`, the latter with the lowest request budget the server had during
-- the burst. A budget with less than one request left means one player emptied what every player
-- of the server saves with (E6).
local InvariantTypes = require("./InvariantTypes")

local checkActionCost: InvariantTypes.Check = function(facts, report)
    local started: { [string]: { t: number, requests: number } } = {}
    for _, event in facts.events do
        local server = event.server
        if server and event.kind == "spamStart" then
            started[server] = { t = event.t, requests = event.amount or 0 }
        elseif server and event.kind == "spamEnd" and started[server] then
            local start = started[server]
            if event.t ~= start.t then
                table.insert(report.violations, {
                    id = "A1",
                    rule = "an ordinary action yielded",
                    t = event.t,
                    server = server,
                    user = event.user,
                    detail = `{event.detail or "?"} actions took {event.t - start.t} s`,
                })
            end
            local requests = (event.amount or 0) - start.requests
            if requests ~= 0 then
                table.insert(report.violations, {
                    id = "E6",
                    rule = "ordinary actions cost data store requests",
                    t = event.t,
                    server = server,
                    user = event.user,
                    detail = `{requests} requests for {event.detail or "?"} actions`,
                })
            end
        elseif server and event.kind == "burstEnd" and (event.amount or 1) < 1 then
            table.insert(report.violations, {
                id = "E6",
                rule = "the actions of one player emptied the request budget of the server",
                t = event.t,
                server = server,
                user = event.user,
                detail = `{event.detail or "?"} actions asked for in the burst`,
            })
        end
    end
end

return checkActionCost
