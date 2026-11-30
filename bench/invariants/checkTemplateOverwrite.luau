-- E5: a failed load destroys nothing. A session that started with less progress than the key held
-- when it loaded (the read failed and the library went on with empty or older data) must never
-- write that key. The first such write of each session is the breach: it is the template, or what
-- grew from it, saved over existing data.
local InvariantTypes = require("./InvariantTypes")

local checkTemplateOverwrite: InvariantTypes.Check = function(facts, report)
    local byseq: { [number]: InvariantTypes.ProfileCommit } = {}
    for _, list in facts.commits do
        for _, commit in list do
            byseq[commit.seq] = commit
        end
    end
    -- Progress each key holds as the history goes, and the sessions that loaded less, by
    -- "server/user", with what the key held then.
    local stored: { [number]: number } = {}
    local blind: { [string]: number } = {}

    for _, event in facts.events do
        local user, server = event.user, event.server
        if event.kind == "loaded" and user and server and event.amount then
            local held = stored[user] or 0
            if event.amount < held then
                blind[`{server}/{user}`] = held
            else
                blind[`{server}/{user}`] = nil
            end
        end
        local commit = byseq[event.seq]
        if commit ~= nil and commit.user ~= nil then
            local visit = `{commit.server}/{commit.user}`
            local held = blind[visit]
            local data = commit.stored.data
            if held ~= nil and data ~= nil and data.earned < (stored[commit.user] or 0) then
                blind[visit] = nil
                table.insert(report.violations, {
                    id = "E5",
                    rule = "a session that loaded less than the key held wrote over it",
                    t = commit.t,
                    server = commit.server,
                    user = commit.user,
                    detail = `the key held {held} earns when the session loaded, and {stored[commit.user] or 0} when it wrote {data.earned}`,
                })
            end
            stored[commit.user] = if data then data.earned else 0
        end
    end
end

return checkTemplateOverwrite
