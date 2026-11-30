-- P1: only the holder of a record writes its owned data.
--
-- For every write that changes the player data of a profile key, the writer must be the server
-- that held the record in the version it replaced. The one other writer allowed is a server in the
-- middle of loading a record nobody holds. Three more things are breaches of the same guarantee:
-- the session counter of a key going down, a server taking the lock outside a load (a lock that is
-- absent is not one's own), and, for a library with no lock in the key, a write by a server that
-- is not the last one to have loaded the profile. The tools of a library are not game servers:
-- what they write is judged by `checkTools`.
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")

local checkOwnerWrites: InvariantTypes.Check = function(facts, report)
    -- Loads in progress, by user then server, as the history goes.
    local loading: { [number]: { [string]: boolean } } = {}
    local previous: { [string]: InvariantTypes.ProfileCommit } = {}
    local byseq: { [number]: InvariantTypes.ProfileCommit } = {}
    for _, list in facts.commits do
        for _, commit in list do
            byseq[commit.seq] = commit
        end
    end

    local function violate(commit: InvariantTypes.ProfileCommit, rule: string, detail: string)
        table.insert(report.violations, {
            id = "P1",
            rule = rule,
            t = commit.t,
            server = commit.server,
            user = commit.user,
            detail = detail,
        })
    end

    for _, event in facts.events do
        local user, server = event.user, event.server
        if user and server and event.kind == "loadStart" then
            loading[user] = loading[user] or {}
            loading[user][server] = true
        elseif user and server and (event.kind == "loaded" or event.kind == "loadFailed") then
            loading[user] = loading[user] or {}
            loading[user][server] = nil
        end
        local commit = byseq[event.seq]
        if commit ~= nil and commit.user ~= nil then
            local before = previous[commit.key]
            local isLoading = loading[commit.user] ~= nil and loading[commit.user][commit.server] == true
            if before ~= nil and commit.server ~= SimFormat.TOOLS_OWNER then
                local rightful = facts.holderAt(commit.user, commit.seq - 1)
                local changed = before.dataText ~= "" and before.dataText ~= commit.dataText
                if changed and rightful ~= commit.server and not (rightful == nil and isLoading) then
                    violate(
                        commit,
                        "write by a server that does not hold the record",
                        `{commit.server} changed the data while {rightful or "nobody"} held the record`
                    )
                end
                local epoch, earlier = commit.stored.epoch, before.stored.epoch
                if epoch ~= nil and earlier ~= nil and epoch < earlier then
                    violate(commit, "session counter went down", `{earlier} then {epoch}`)
                end
                if
                    facts.adapter.locksInKey
                    and commit.holder == commit.server
                    and before.holder ~= commit.server
                    and not isLoading
                then
                    violate(commit, "lock taken outside a load", `the key was held by {before.holder or "nobody"}`)
                end
            end
            previous[commit.key] = commit
        end
    end
end

return checkOwnerWrites
