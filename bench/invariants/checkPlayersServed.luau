-- P4: a player who arrives on a server gets a session or is sent away, and never stays in between.
-- Every arrival must end in a loaded session, a failed load or a kick, unless the player left or
-- the server stopped first. This is what catches a game or a library that keys state by the Player
-- object, or that confuses two visits of one player. Load times and failures are measured.
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

local checkPlayersServed: InvariantTypes.Check = function(facts, report)
    -- Arrivals still waiting for an answer, by "server/user".
    local waiting: { [string]: { t: number, server: string, user: number } } = {}
    local metrics = report.metrics
    local settling = false
    local closing: { [string]: boolean } = {}
    for _, event in facts.events do
        local server, user = event.server, event.user
        if event.kind == "shutdownStart" and server then
            closing[server] = true
        end
        if event.kind == "scenarioEnd" then
            settling = true
        end
        if server and user then
            local visit = `{server}/{user}`
            if event.kind == "connect" then
                waiting[visit] = { t = event.t, server = server, user = user }
            elseif event.kind == "loaded" then
                metrics.loads += 1
                local arrival = waiting[visit]
                if arrival then
                    metrics.maxLoadSeconds = math.max(metrics.maxLoadSeconds, event.t - arrival.t)
                    waiting[visit] = nil
                end
            elseif event.kind == "loadFailed" then
                if event.detail == "failed" then
                    metrics.loadFailures += 1
                end
                waiting[visit] = nil
            elseif event.kind == "kick" then
                -- Sessions ended by a shutdown are not players sent away mid-game.
                if not settling and not closing[server] then
                    metrics.kicks += 1
                end
                waiting[visit] = nil
            elseif event.kind == "disconnect" then
                waiting[visit] = nil
            end
        end
    end
    for _, visit in sortedKeys(waiting) do
        local arrival = waiting[visit]
        local stopped = facts.endedAt[arrival.server]
        -- A server that stopped, or was still frozen at the end, owes no answer.
        local frozenAtEnd = false
        local intervals: { InvariantTypes.Interval } = facts.frozen[arrival.server] or {}
        for _, interval in intervals do
            frozenAtEnd = frozenAtEnd or interval.to >= facts.restAt
        end
        if stopped == nil and not frozenAtEnd then
            table.insert(report.violations, {
                id = "P4",
                rule = "a player stayed on a server with neither a session nor a refusal",
                t = arrival.t,
                server = arrival.server,
                user = arrival.user,
                detail = "no load result for this arrival",
            })
        end
    end
end

return checkPlayersServed
