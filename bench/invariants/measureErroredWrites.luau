-- E1, what a library does with a write whose outcome it could not see.
--
-- The fake records every write that landed while its call raised. For each one on a profile key,
-- the next save the library reports for that player on that server tells how it took it: a library
-- that records its last write in the key (`lastSession`) can recognise the write as its own and
-- report it saved; one that does not can only fail or write again. The same question is asked of
-- releases: a release whose write landed (the lock left the key) but that was not reported saved.
-- These are measures, not breaches: they say how much a game can learn from the library's answers.
local InvariantTypes = require("./InvariantTypes")

local measureErroredWrites: InvariantTypes.Check = function(facts, report)
    local metrics = report.metrics
    local adapter = facts.adapter
    -- Faults waiting for the library's next report, by "server/user".
    local pending: { [string]: boolean } = {}
    -- When each release in flight started, by "server/user".
    local releasing: { [string]: number } = {}

    for _, list in facts.commits do
        for _, commit in list do
            if commit.stored.lastSession ~= nil then
                metrics.recognisesOwnWrite = true
            end
        end
    end

    for _, event in facts.events do
        local server = event.server
        if server and event.kind == "fault" and event.detail == "committedError" and event.store == adapter.store then
            local user = if event.key then adapter.userOf(event.key) else nil
            if user then
                metrics.erroredWrites += 1
                pending[`{server}/{user}`] = true
            end
        elseif server and event.user then
            local visit = `{server}/{event.user}`
            if event.kind == "save" and pending[visit] then
                pending[visit] = nil
                if event.result == "Saved" and metrics.recognisesOwnWrite then
                    metrics.erroredWritesRecognised += 1
                end
            elseif event.kind == "releaseStart" then
                releasing[visit] = event.seq
            elseif event.kind == "releaseEnd" and releasing[visit] then
                metrics.releases += 1
                local landed = false
                local written: { InvariantTypes.ProfileCommit } = facts.commits[adapter.keyOf(event.user)] or {}
                for _, commit in written do
                    if commit.server == server and commit.seq > releasing[visit] and commit.seq < event.seq then
                        landed = true
                    end
                end
                if landed and event.result ~= "Saved" then
                    metrics.releasesMisreported += 1
                end
                releasing[visit] = nil
            end
        end
    end
end

return measureErroredWrites
