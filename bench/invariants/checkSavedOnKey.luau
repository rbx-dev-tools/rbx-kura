-- E1: a save reported as saved is on the key. For every save a library reported "Saved" with the
-- data it says it stored, the server must have committed exactly that data to the profile key, no
-- later than the report.
local InvariantTypes = require("./InvariantTypes")
local stableEncode = require("../fakes/stableEncode")

local checkSavedOnKey: InvariantTypes.Check = function(facts, report)
    for _, event in facts.events do
        local user, server = event.user, event.server
        if event.kind == "save" and event.result == "Saved" and user and server then
            local claimed = if event.value ~= nil then stableEncode(event.value) else nil
            local found = false
            local written: { InvariantTypes.ProfileCommit } = facts.commits[facts.adapter.keyOf(user)] or {}
            for _, commit in written do
                if commit.seq > event.seq then
                    break
                end
                if commit.server == server and (claimed == nil or commit.dataText == claimed) then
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
