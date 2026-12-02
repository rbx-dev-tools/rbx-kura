-- X5, T6, N4 and X1: what the tools of a library promise, judged on what the game servers did
-- after a tool reported that it was done.
--
-- X5, erasure: a session that was open before the erasure never writes the player's data again.
-- T6, refund: at rest, the refund is in the profile exactly once when the purchase was granted
-- before it, never when the purchase is not there, or still waits in the record.
-- N4, isolated tester: while a player is isolated, the first load gives a fresh profile and no
-- game server changes the production profile.
-- X1, switch: once a channel has been off for the bound, no value moves through it. Only moves
-- the library itself carried are judged, since a move the game does by hand knows no switch.
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")

local checkTools: InvariantTypes.Check = function(facts, report)
    local erasedAt: { [number]: number } = {}
    local sessionSince: { [string]: number } = {}
    local isolated: { [number]: { fresh: boolean, wrote: boolean } } = {}
    local offSince: { [string]: number } = {}
    local held: { [string]: string } = {}

    local function violate(
        id: string,
        rule: string,
        event: { t: number },
        server: string?,
        user: number?,
        detail: string
    )
        table.insert(
            report.violations,
            { id = id, rule = rule, t = event.t, server = server, user = user, detail = detail }
        )
    end

    for _, event in facts.events do
        local user, server = event.user, event.server
        local done = event.kind == "tool" and event.result == "done"
        if done and user and event.id == "erase" then
            erasedAt[user] = event.seq
        elseif done and user and event.id == "isolateOn" then
            isolated[user] = { fresh = false, wrote = false }
        elseif done and user and event.id == "isolateOff" then
            isolated[user] = nil
        elseif done and event.id == "switchOff" and event.detail then
            offSince[event.detail] = event.t
        elseif done and event.id == "switchOn" and event.detail then
            offSince[event.detail] = nil
        elseif done and user and event.id == "refund" and event.detail then
            -- Judged at rest, below.
            continue
        elseif user and server and event.kind == "loaded" then
            sessionSince[`{server}/{user}`] = event.seq
            local isolation = isolated[user]
            if isolation ~= nil and not isolation.fresh then
                isolation.fresh = true
                if (event.amount or 0) > 0 then
                    violate(
                        "N4",
                        "an isolated tester was given the production profile",
                        event,
                        server,
                        user,
                        `{event.amount} earns loaded`
                    )
                end
            end
        elseif user and server and event.kind == "sessionEnd" then
            sessionSince[`{server}/{user}`] = nil
        end

        local moved = (event.kind == "giftEnd" or event.kind == "tradeEnd") and event.result == "done"
        moved = moved or (InvariantFormat.OUTFLOWS[event.kind] == true and event.result == "sent")
        local channel = event.detail
        if
            moved
            and channel
            and offSince[channel]
            and event.t > offSince[channel] + InvariantFormat.SWITCH_BOUND_SECONDS
        then
            violate(
                "X1",
                "value moved through a channel that had been switched off",
                event,
                server,
                user,
                `{event.kind} {event.id or ""}, {string.format("%.1f", event.t - offSince[channel])} s after {channel} was turned off`
            )
        end

        local commit = facts.commitAt[event.seq]
        if commit ~= nil and commit.user ~= nil and commit.server ~= SimFormat.TOOLS_OWNER then
            local visit = `{commit.server}/{commit.user}`
            local erased, since = erasedAt[commit.user], sessionSince[visit]
            if commit.stored.data ~= nil and erased and since and since < erased then
                sessionSince[visit] = nil
                violate(
                    "X5",
                    "the data of an erased player was written again",
                    commit,
                    commit.server,
                    commit.user,
                    "by a session opened before the erasure"
                )
            end
            local isolation = isolated[commit.user]
            local before = held[commit.key]
            if isolation ~= nil and not isolation.wrote and before ~= nil and before ~= commit.dataText then
                isolation.wrote = true
                violate(
                    "N4",
                    "the production profile was written while its player was isolated",
                    commit,
                    commit.server,
                    commit.user,
                    commit.key
                )
            end
        end
        if commit ~= nil then
            held[commit.key] = commit.dataText
        end
    end

    -- A refund is applied once when the record had granted the purchase by the time the refund was
    -- placed, never twice, and never to a purchase the record does not hold (T6). A refund placed
    -- before the grant was saved may be refused (`NotGranted`, recorded): it then does nothing.
    local function grantedBefore(user: number, purchase: string, seq: number): boolean
        local commits: { InvariantTypes.ProfileCommit } = facts.commits[facts.adapter.keyOf(user)] or {}
        for _, commit in commits do
            local data = commit.stored.data
            if commit.seq < seq and data ~= nil and (data.purchases[purchase] or 0) > 0 then
                return true
            end
        end
        return false
    end
    local started: { [string]: number } = {}
    for _, event in facts.events do
        local user, purchase = event.user, event.detail
        if event.kind == "toolStart" and event.id == "refund" and purchase then
            started[purchase] = event.seq
        elseif event.kind == "tool" and event.id == "refund" and event.result == "done" and user and purchase then
            local data = facts.finalProfiles[user]
            local applied = if data then data.refunds[purchase] or 0 else 0
            local granted = data ~= nil and (data.purchases[purchase] or 0) > 0
            local owed = grantedBefore(user, purchase, started[purchase] or event.seq)
            local wrong = applied > 1 or (applied == 1 and not granted) or (applied == 0 and owed)
            if wrong and not facts.finalTransit[purchase] and facts.erasedAt[user] == nil then
                violate(
                    "T6",
                    "a refund was not applied exactly once",
                    event,
                    event.server,
                    user,
                    `{purchase} refunded {applied} times at rest, granted {granted}, before the refund {owed}`
                )
            end
        end
    end
end

return checkTools
