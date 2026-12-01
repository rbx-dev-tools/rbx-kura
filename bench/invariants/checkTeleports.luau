-- E9: a player sent to another server finds everything there, and is never sent while their data
-- is unsaved. Read from the events of the game and of the platform:
--
--   teleportStart, teleportEnd   the game asks the library to teleport a player, and the answer
--   teleport                     the call to TeleportService, with the destination and its fate
--   loaded                       a session of the player on a server
--
-- The call to TeleportService must come while the source no longer holds the record, and never
-- in a teleport the library answered as cancelled. The destination must load within
-- `TELEPORT_LOAD_SECONDS`: the record was free. A player who was not sent after all (the call
-- raised, or `TeleportInitFailed` came) must get a session on the source again. What the player
-- had is judged by the loss measure, as for any change of server.
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimTypes = require("../sim/SimTypes")
local sortedKeys = require("../game/sortedKeys")

-- A player the platform sent, or failed to send: where the next session is expected.
type Awaited = { event: SimTypes.Event, server: string, bound: number? }

local checkTeleports: InvariantTypes.Check = function(facts, report)
    local function breach(event: SimTypes.Event, rule: string, detail: string)
        table.insert(report.violations, {
            id = "E9",
            rule = rule,
            t = event.t,
            server = event.server,
            user = event.user,
            detail = detail,
        })
    end

    -- Calls to TeleportService made inside the teleport a game has in progress, by "server/user".
    local calls: { [string]: number } = {}
    local awaited: { [number]: Awaited } = {}
    for _, event in facts.events do
        local server, user = event.server, event.user
        if server == nil or user == nil then
            continue
        end
        local visit = `{server}/{user}`
        if event.kind == "teleportStart" then
            calls[visit] = 0
        elseif event.kind == "teleport" then
            calls[visit] = (calls[visit] or 0) + 1
            if facts.adapter.locksInKey and facts.holderAt(user, event.seq) == server then
                breach(event, "a player was sent while the server still held their record", `to {event.detail or "?"}`)
            end
            if event.result == "arrive" and event.detail ~= nil then
                awaited[user] = { event = event, server = event.detail, bound = InvariantFormat.TELEPORT_LOAD_SECONDS }
            else
                -- The call raised, or TeleportInitFailed follows: the player stays on the source.
                awaited[user] = { event = event, server = server, bound = nil }
            end
        elseif event.kind == "teleportEnd" then
            local sent = calls[visit] or 0
            calls[visit] = nil
            if event.result == "SaveFailed" or event.result == "SaveUnknown" then
                if sent > 0 then
                    breach(event, "a player was sent although the save was not confirmed", event.result)
                end
            end
        elseif event.kind == "loaded" then
            local waiting = awaited[user]
            if waiting ~= nil and waiting.server == server then
                awaited[user] = nil
                local seconds = event.t - waiting.event.t
                if waiting.bound ~= nil and seconds > waiting.bound then
                    breach(
                        event,
                        "the destination of a teleport waited for the record",
                        string.format("%.1f s after the player was sent from %s", seconds, waiting.event.server or "?")
                    )
                end
            end
        elseif event.kind == "disconnect" or event.kind == "kick" then
            -- The player left by themselves or was sent away: nobody owes them a session.
            awaited[user] = nil
        end
    end
    for _, user in sortedKeys(awaited) do
        local waiting = awaited[user]
        -- A server that stopped soon after owed nothing more; one that lived on did.
        local lived = (facts.endedAt[waiting.server] or facts.restAt) - waiting.event.t
        if lived > InvariantFormat.TELEPORT_SESSION_SECONDS then
            breach(
                waiting.event,
                "a teleported player never got a session where they were expected",
                `expected on {waiting.server}`
            )
        end
    end
end

return checkTeleports
