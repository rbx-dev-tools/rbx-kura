-- N1 and N5: the names of the keys and of the stores.
--
-- N1: the function that builds a player's key has an inverse. Every player who connected must
-- come back from their own key, whatever the size of the id (a global id or a scoped one).
-- N5: changing a name loses nothing silently. A server whose build has another store name version than
-- the first build of the run must not open a session unless the build states the reset.
local InvariantTypes = require("./InvariantTypes")

local checkNaming: InvariantTypes.Check = function(facts, report)
    local adapter = facts.adapter
    local checked: { [number]: boolean } = {}
    local first: InvariantTypes.ServerBuild? = nil
    for _, build in facts.builds do
        if first == nil or build.seq < first.seq then
            first = build
        end
    end

    for _, event in facts.events do
        local user, server = event.user, event.server
        if event.kind == "connect" and user and not checked[user] then
            checked[user] = true
            local key = adapter.keyOf(user)
            if adapter.userOf(key) ~= user then
                table.insert(report.violations, {
                    id = "N1",
                    rule = "the key of a player does not read back as that player",
                    t = event.t,
                    user = user,
                    detail = `{key} reads back as {adapter.userOf(key) or "nobody"}`,
                })
            end
        elseif event.kind == "loaded" and user and server and first ~= nil then
            local build = facts.builds[server]
            if build ~= nil and build.storeVersion ~= first.storeVersion and not build.acknowledgedReset then
                table.insert(report.violations, {
                    id = "N5",
                    rule = "a session was opened under a new store name version with no stated reset",
                    t = event.t,
                    server = server,
                    user = user,
                    detail = `store name version {build.storeVersion} after {first.storeVersion}, {event.amount or 0} earns loaded`,
                })
            end
        end
    end
end

return checkNaming
