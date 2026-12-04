-- The records `store.setDebug(true, ids)` traces alone (X7), by id. The list comes from the game,
-- often from a live config: an entry that cannot be an id raises, naming what it was.
local KuraTypes = require("../../KuraTypes")

local function traceSet(ids: { KuraTypes.Id }): { [KuraTypes.Id]: boolean }
    local set: { [KuraTypes.Id]: boolean } = {}
    for _, id in ids do
        if type(id) ~= "number" and type(id) ~= "string" then
            error(`setDebug: each id is a user id or a world id, got a {typeof(id)}`, 3)
        end
        set[id] = true
    end
    return set
end

return traceSet
