-- E10: the renewals of a full server stay within a stated share of the write budget.
--
-- A scenario brackets a span in which a server only holds its records between `budgetStart`, with
-- the number of players it holds, and `budgetEnd`, with the number of records still held. Every
-- write of that server in the span, to a profile or to another record of a player (N7), is then
-- a renewal of the library. A `budgetStart` whose detail is "measure" holds more than one record
-- per player: its shares are measured and reported, and only the throttle codes and the records
-- held are judged, since the share of E10 is stated for one record per player. They are
-- counted against what the experience may write in that time with that many players
-- (300 + 20 x players a minute) and against the budget of the server (60 + 40 x players): the
-- two shares are measured, the first must stay under `RENEW_BUDGET_SHARE`, no request of the
-- server may have met a throttle code, and every record must still be held at the end.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimTypes = require("../sim/SimTypes")

local checkRenewalBudget: InvariantTypes.Check = function(facts, report)
    local limits = DataStoreFormat.LIMITS
    local metrics = report.metrics
    local started: { [string]: SimTypes.Event } = {}
    for _, event in facts.events do
        local server = event.server
        local start = if server then started[server] else nil
        if server and event.kind == "budgetStart" then
            started[server] = event
        elseif server and start and event.kind == "throttled" then
            metrics.throttled += 1
            table.insert(report.violations, {
                id = "E10",
                rule = "a request met a throttle code on a server that only held its records",
                t = event.t,
                server = server,
                user = if event.key then facts.adapter.userOf(event.key) else nil,
                detail = `{event.id or "a request"}, limit of the {event.detail or "?"}`,
            })
        elseif server and start and event.kind == "budgetEnd" then
            started[server] = nil
            local players = start.amount or 0
            local minutes = (event.t - start.t) / 60
            local writes = 0
            for _, commit in facts.events do
                if
                    commit.kind == "commit"
                    and commit.server == server
                    and commit.t >= start.t
                    and commit.t < event.t
                then
                    writes += 1
                end
            end
            local ofExperience = writes
                / (minutes * (limits.experienceBase + limits.experienceWritePerPlayer * players))
            local ofServer = writes / (minutes * (limits.serverBase + limits.serverPerPlayer * players))
            metrics.writeShare = math.max(metrics.writeShare, ofExperience)
            metrics.serverWriteShare = math.max(metrics.serverWriteShare, ofServer)
            if start.detail ~= "measure" and ofExperience > InvariantFormat.RENEW_BUDGET_SHARE then
                table.insert(report.violations, {
                    id = "E10",
                    rule = "the renewals of a full server took more than their share of the write budget",
                    t = event.t,
                    server = server,
                    user = nil,
                    detail = string.format(
                        "%d writes in %.0f minutes for %d players: %.1f %% of the budget of the experience",
                        writes,
                        minutes,
                        players,
                        ofExperience * 100
                    ),
                })
            end
            if (event.amount or 0) < players then
                table.insert(report.violations, {
                    id = "E3",
                    rule = "a record of a server with no fault was not held to the end",
                    t = event.t,
                    server = server,
                    user = nil,
                    detail = `{event.amount or 0} of {players} records held`,
                })
            end
        end
    end
end

return checkRenewalBudget
