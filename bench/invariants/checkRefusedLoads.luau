-- S2, S3 and I4: a load that was refused changed nothing. When a load is refused because a
-- migration failed (S2), because a migration the build does not know ran on the record (S3) or
-- because the data cannot be read (I4), the record must stay exactly as it was: the player is
-- sent away and nothing of the attempt is saved. Every write of that server to that key, from the
-- start of the load to its next load of the same player, must leave the player data as it found
-- it. Writing the lock and nothing else is allowed.
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")

type Attempt = {
    -- The requirement the refusal answers to, once the load was refused.
    refused: string?,
    reason: string?,
    -- The first write of the attempt that changed the data.
    changed: InvariantTypes.ProfileCommit?,
    reported: boolean,
}

local checkRefusedLoads: InvariantTypes.Check = function(facts, report)
    -- The load of each server for each player, by "server/user", from its start.
    local attempts: { [string]: Attempt } = {}
    -- The player data each key held before the current event.
    local held: { [string]: string } = {}

    local function judge(attempt: Attempt)
        local commit, id = attempt.changed, attempt.refused
        if commit ~= nil and id ~= nil and not attempt.reported then
            attempt.reported = true
            table.insert(report.violations, {
                id = id,
                rule = "a refused load changed the record",
                t = commit.t,
                server = commit.server,
                user = commit.user,
                detail = `the load was refused with {attempt.reason or "?"}, and the server wrote other data`,
            })
        end
    end

    for _, event in facts.events do
        local user, server = event.user, event.server
        if user and server then
            local visit = `{server}/{user}`
            if event.kind == "loadStart" then
                attempts[visit] = { reported = false }
            elseif event.kind == "loaded" then
                attempts[visit] = nil
            elseif event.kind == "loadFailed" and attempts[visit] and event.result then
                local attempt = attempts[visit]
                attempt.refused = InvariantFormat.REFUSALS[event.result]
                attempt.reason = event.result
                judge(attempt)
            end
        end
        local commit = facts.commitAt[event.seq]
        if commit ~= nil then
            local before = held[commit.key]
            local attempt = if commit.user then attempts[`{commit.server}/{commit.user}`] else nil
            if attempt ~= nil and attempt.changed == nil and before ~= nil and before ~= "" then
                if commit.dataText ~= before then
                    attempt.changed = commit
                    judge(attempt)
                end
            end
            held[commit.key] = commit.dataText
        end
    end
end

return checkRefusedLoads
