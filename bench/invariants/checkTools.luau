-- X5, T6, N4 and X1: what the tools of a library promise, judged on what the game servers did
-- after a tool reported that it was done.
--
-- X5, erasure: a session that was open before the erasure never writes the player's data again.
-- T6, refund: at rest, the refund is in the profile exactly once, or still waits in the record.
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

    for _, event in facts.events do
        local user, purchase = event.user, event.detail
        if event.kind == "tool" and event.id == "refund" and event.result == "done" and user and purchase then
            local data = facts.finalProfiles[user]
            local applied = if data then data.refunds[purchase] or 0 else 0
            if applied ~= 1 and not facts.finalTransit[purchase] then
                violate(
                    "T6",
                    "a refund was not applied exactly once",
                    event,
                    event.server,
                    user,
                    `{purchase} refunded {applied} times at rest`
                )
            end
        end
    end
end

return checkTools
