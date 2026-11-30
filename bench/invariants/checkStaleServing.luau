-- P2: no value leaves a profile through a server that no longer holds it, and the measure of how
-- long such a server goes on serving.
--
-- A server serves a player from the moment its load ends until it stops acting on the profile: the
-- player's leave is handled, the session is lost, or the server is gone. Whenever, in that time,
-- the record is held by someone else (or by nobody: taken, then released), the server is stale.
-- The seconds it stays so, not counting those it spent frozen, are one stale window. Every gift,
-- trade, drop or deposit it lets through meanwhile is a breach. A transaction that ended abandoned
-- moved nothing and is not counted.
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")

type Serving = { stale: boolean, since: number }

local function frozenSeconds(intervals: { InvariantTypes.Interval }?, from: number, to: number): number
    local total = 0
    local list: { InvariantTypes.Interval } = intervals or {}
    for _, interval in list do
        total += math.max(0, math.min(interval.to, to) - math.max(interval.from, from))
    end
    return total
end

local checkStaleServing: InvariantTypes.Check = function(facts, report)
    -- By user then server.
    local serving: { [number]: { [string]: Serving } } = {}
    local metrics = report.metrics

    local function close(server: string, state: Serving, at: number)
        if state.stale then
            local ended = math.min(at, facts.endedAt[server] or at)
            local seconds = ended - state.since - frozenSeconds(facts.frozen[server], state.since, ended)
            if seconds > 0 then
                table.insert(metrics.staleWindows, seconds)
                metrics.maxStaleSeconds = math.max(metrics.maxStaleSeconds, seconds)
            end
            state.stale = false
        end
    end

    -- Brings every server serving `user` up to date with who holds the record after event `seq`.
    local function refresh(user: number, seq: number, at: number)
        local holder = facts.holderAt(user, seq)
        local states: { [string]: Serving } = serving[user] or {}
        for server, state in states do
            local stale = holder ~= server
            if stale and not state.stale then
                state.stale = true
                state.since = at
            elseif not stale then
                close(server, state, at)
            end
        end
    end

    for _, event in facts.events do
        local user, server = event.user, event.server
        if event.kind == "commit" and event.key and event.store == facts.adapter.store then
            local owner = facts.adapter.userOf(event.key)
            if owner then
                refresh(owner, event.seq, event.t)
            end
        elseif user and server then
            local states: { [string]: Serving } = serving[user] or {}
            serving[user] = states
            if event.kind == "loaded" then
                states[server] = { stale = false, since = event.t }
                refresh(user, event.seq, event.t)
            elseif event.kind == "leave" or event.kind == "sessionEnd" then
                if states[server] then
                    close(server, states[server], event.t)
                    states[server] = nil
                end
            elseif
                InvariantFormat.OUTFLOWS[event.kind]
                and states[server]
                and states[server].stale
                and not (event.id and facts.abandoned[event.id])
            then
                table.insert(report.violations, {
                    id = "P2",
                    rule = "value left through a server that no longer holds the record",
                    t = event.t,
                    server = server,
                    user = user,
                    detail = `{event.kind} {event.id or ""} while {facts.holderAt(user, event.seq) or "nobody"} held the record`,
                })
            end
        end
    end
    for _, states in serving do
        for server, state in states do
            close(server, state, facts.restAt)
        end
    end
end

return checkStaleServing
