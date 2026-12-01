-- N8: the list of a player's records is always right, at rest. For every player who connected,
-- against what the stores hold when the run came to rest:
--
--   every key of the player's own store has an entry in the index of the profile, whatever its
--   state ("creating" and "deleting" stand for a step under way, which the next load finishes);
--   every "ready" entry has its key;
--   every member record is listed in the members of its world, whatever the state.
--
-- A player a tool erased is skipped: what they owned is gone on purpose.
local InvariantTypes = require("./InvariantTypes")

local checkRecords: InvariantTypes.Check = function(facts, report)
    local adapter = facts.adapter
    local layout, backend, world = adapter.records, facts.backend, adapter.world
    if layout == nil or backend == nil or world == nil then
        return
    end
    local seen: { [number]: boolean } = {}
    for _, event in facts.events do
        local user = event.user
        if event.kind ~= "connect" or user == nil or seen[user] or facts.erasedAt[user] ~= nil then
            continue
        end
        seen[user] = true
        local function breach(rule: string, detail: string)
            table.insert(report.violations, { id = "N8", rule = rule, t = facts.restAt, user = user, detail = detail })
        end
        local index = layout.index((backend.read(adapter.store, adapter.keyOf(user))))
        local present: { [string]: boolean } = {}
        for _, key in backend.keys(layout.ownStore(user)) do
            present[key] = true
            if index[key] == nil then
                breach("a record of the player is in no entry of the index", key)
            end
            local worldId = layout.worldOf(key)
            if worldId ~= nil then
                local members = layout.members((backend.read(world.store, layout.worldKey(worldId))))
                if members[user] == nil then
                    breach("a member record is not listed in the members of its world", `{key} in {worldId}`)
                end
            end
        end
        for key, state in index do
            if state == "ready" and not present[key] then
                breach("a ready entry of the index has no record", key)
            end
        end
    end
end

return checkRecords
