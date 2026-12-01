-- E3: the library never takes the share of the request budget the game keeps for itself.
--
-- A scenario brackets a span (`reserveStart` with the players of the server and, as `detail`, the
-- reserve the game set; `reserveEnd` with the records still held) in which the game of that server
-- makes its own requests. The writes of the server to the profile keys are the library's. In any
-- minute of the span they must fit in what the players bring to the write budget of the
-- experience (20 a minute each), less the reserve; no request of the server may have met a
-- throttle code; and every record must still be held at the end.
--
-- The library counts a write when it leaves, by the second, and a commit is seen when it lands:
-- a minute of commits may hold the writes of two more seconds.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimTypes = require("../sim/SimTypes")

local checkBudgetReserve: InvariantTypes.Check = function(facts, report)
    local limits = DataStoreFormat.LIMITS
    local started: { [string]: SimTypes.Event } = {}
    for _, event in facts.events do
        local server = event.server
        local start = if server then started[server] else nil
        if server and event.kind == "reserveStart" then
            started[server] = event
        elseif server and start and event.kind == "throttled" then
            report.metrics.throttled += 1
            table.insert(report.violations, {
                id = "E3",
                rule = "a request met a throttle code on a server whose library keeps a reserve",
                t = event.t,
                server = server,
                user = if event.key then facts.adapter.userOf(event.key) else nil,
                detail = `{event.id or "a request"}, limit of the {event.detail or "?"}`,
            })
        elseif server and start and event.kind == "reserveEnd" then
            started[server] = nil
            local players = start.amount or 0
            local reserve = tonumber(start.detail) or 0
            local allowance = (1 - reserve) * limits.experienceWritePerPlayer * players
            local times: { number } = {}
            for _, commits in facts.commits do
                for _, commit in commits do
                    if commit.server == server and commit.t >= start.t and commit.t < event.t then
                        table.insert(times, commit.t)
                    end
                end
            end
            table.sort(times)
            local most, mostAt, first = 0, start.t, 1
            for last, t in times do
                while times[first] <= t - InvariantFormat.RESERVE_WINDOW_SECONDS do
                    first += 1
                end
                if last - first + 1 > most then
                    most, mostAt = last - first + 1, t
                end
            end
            local allowed = allowance * (1 + InvariantFormat.RESERVE_WINDOW_SLACK)
            if most > allowed then
                table.insert(report.violations, {
                    id = "E3",
                    rule = "the library took from the share of the write budget the game keeps",
                    t = mostAt,
                    server = server,
                    user = nil,
                    detail = string.format(
                        "%d writes in a minute for %d players and a reserve of %.2f: %.0f allowed",
                        most,
                        players,
                        reserve,
                        allowance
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

return checkBudgetReserve
