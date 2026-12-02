-- T3, X4, X2, X5 and I4: what support's tools promise, judged on the history and the settled state.
--
-- T3, an order (`orderGrant`): once the stores settled, the credit `order/<id>` is in the
-- profile exactly once when the tool reported the order placed, and at most once when it gave up
-- (the write may have landed), unless the order still waits in the record.
-- X4, a hold: no value leaves a record whose stored state is on hold with no lift waiting. The
-- owner applies a hold in memory before the write that carries it, so the check is late by a
-- write and never early; a lift that waits in the key may already be applied, so it ends the check.
-- X2, X5 and I4, a restore, an erasure or a repair: done while a session that was open when the
-- tool started is still open on a server that runs and is not frozen, the tool took a record a
-- live session held. A server whose session the tool fenced is frozen or gone, never serving.
-- X2 again: a session opened before a restore never writes the player's data after it.
-- I4, a repair: the record loads afterwards, and the settled record is not corrupt.
local GameFormat = require("../game/GameFormat")
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")

-- The requirement each tool that takes a record answers to.
local TAKERS: { [string]: string } = { restore = "X2", erase = "X5", repair = "I4" }

local checkSupport: InvariantTypes.Check = function(facts, report)
    local function violate(id: string, rule: string, t: number, server: string?, user: number?, detail: string)
        table.insert(report.violations, { id = id, rule = rule, t = t, server = server, user = user, detail = detail })
    end

    local function frozenAt(server: string, t: number): boolean
        local intervals: { InvariantTypes.Interval } = facts.frozen[server] or {}
        for _, interval in intervals do
            if t >= interval.from and t <= interval.to then
                return true
            end
        end
        return false
    end

    -- The sessions open on each server, by user then server, with the sequence of their load.
    local open: { [number]: { [string]: number } } = {}
    local toolStart: { [string]: number } = {}
    local restoredSeq: { [number]: number } = {}
    local heldNow: { [number]: boolean } = {}

    for _, event in facts.events do
        local user, server = event.user, event.server
        if user and server and event.kind == "loaded" then
            local sessions = open[user] or {}
            open[user] = sessions
            sessions[server] = event.seq
        elseif user and server and (event.kind == "releaseStart" or event.kind == "sessionEnd") then
            local sessions = open[user]
            if sessions ~= nil then
                sessions[server] = nil
            end
        elseif event.kind == "toolStart" and user and event.id then
            toolStart[`{event.id}/{user}`] = event.seq
        elseif event.kind == "tool" and event.result == "done" and user and event.id and TAKERS[event.id] then
            local since = toolStart[`{event.id}/{user}`] or event.seq
            local sessions: { [string]: number } = open[user] or {}
            for holder, loadedAt in sessions do
                local ended = facts.endedAt[holder]
                local alive = (ended == nil or ended > event.t) and not frozenAt(holder, event.t)
                if alive and loadedAt < since then
                    violate(
                        TAKERS[event.id],
                        "a tool took a record a live session held",
                        event.t,
                        holder,
                        user,
                        `{event.id} done while {holder} served the session it loaded before the tool started`
                    )
                end
            end
            if event.id == "restore" then
                restoredSeq[user] = event.seq
            end
        elseif (InvariantFormat.OUTFLOWS[event.kind] == true and event.result == "sent") and user then
            local other = if event.kind == "trade" then event.other else nil
            if heldNow[user] or (other ~= nil and heldNow[other]) then
                violate(
                    "X4",
                    "value left a record on hold",
                    event.t,
                    server,
                    user,
                    `{event.kind} {event.id or ""} while the stored record of {if heldNow[user] then user else other} is on hold`
                )
            end
        end

        local commit = facts.commitAt[event.seq]
        if commit ~= nil and commit.user ~= nil then
            heldNow[commit.user] = commit.stored.held == true
            local restored = restoredSeq[commit.user]
            local sessions = open[commit.user]
            local since = if sessions ~= nil then sessions[commit.server] else nil
            if
                restored ~= nil
                and since ~= nil
                and since < restored
                and commit.server ~= SimFormat.TOOLS_OWNER
                and commit.stored.data ~= nil
            then
                sessions[commit.server] = nil
                violate(
                    "X2",
                    "a session older than a restore wrote the player's data after it",
                    commit.t,
                    commit.server,
                    commit.user,
                    "by a session opened before the restore"
                )
            end
        end
    end

    local settled = facts.settled
    for _, event in facts.events do
        local user, orderId = event.user, event.detail
        if
            event.kind == "tool"
            and event.id == "orderGrant"
            and user
            and orderId
            and facts.erasedAt[user] == nil
            and facts.restoredAt[user] == nil
        then
            local credit = GameFormat.ORDER_PREFIX .. orderId
            local data = settled.profiles[user]
            local applied = if data then data.received[credit] or 0 else 0
            local amount = event.amount or 0
            local once = applied == amount
            local wrong = if event.result == "done" then not once else applied ~= 0 and not once
            if wrong and not settled.transit[credit] then
                violate(
                    "T3",
                    "an order was not applied exactly once",
                    event.t,
                    event.server,
                    user,
                    `order {orderId} of {amount} credited {applied} once settled ({event.result})`
                )
            end
        elseif event.kind == "tool" and event.id == "repair" and event.result == "done" and user then
            local stored = settled.stored[user]
            if stored ~= nil and stored.corrupt == true then
                violate("I4", "a repaired record is still corrupt", event.t, event.server, user, "once settled")
            end
        end
    end
end

return checkSupport
