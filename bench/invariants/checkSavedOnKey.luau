-- E1: a save reported as saved is on the key. For every save a library reported "Saved" with the
-- data it says it stored, the server must have committed exactly that data to the profile key, no
-- later than the report. A build that writes in two steps may store the data in an older pair of
-- versions, through the ways back of its steps (S3, design 30.5): that data, exactly, matches too
-- (`olderPairs`).
local InvariantTypes = require("./InvariantTypes")
local olderPairs = require("./olderPairs")
local stableEncode = require("../fakes/stableEncode")

local checkSavedOnKey: InvariantTypes.Check = function(facts, report)
    for _, event in facts.events do
        local user, server = event.user, event.server
        if event.kind == "save" and event.result == "Saved" and user and server then
            local claimed: { [string]: boolean }? = nil
            if event.value ~= nil then
                local texts = { [stableEncode(event.value)] = true }
                local build = facts.builds[server]
                for _, older in olderPairs(event.value, if build then build.steps else {}) do
                    texts[stableEncode(older)] = true
                end
                claimed = texts
            end
            local found = false
            local written: { InvariantTypes.ProfileCommit } = facts.commits[facts.adapter.keyOf(user)] or {}
            for _, commit in written do
                if commit.seq > event.seq then
                    break
                end
                if commit.server == server and (claimed == nil or claimed[commit.dataText]) then
                    found = true
                end
            end
            if not found then
                table.insert(report.violations, {
                    id = "E1",
                    rule = "reported Saved, but that data was never written to the key by this server",
                    t = event.t,
                    server = server,
                    user = user,
                    detail = "no matching write",
                })
            end
        end
    end
end

return checkSavedOnKey
