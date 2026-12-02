-- Counts the reloads of a record the library may run by itself after a teleport that did not
-- happen (requirement E9), by id: from the call to teleport until its reload answered, and for the
-- reload that settles an unknown outcome. `host.reloading` reads it, so `bindPlayersAsync` neither
-- starts a second load of that player while one is on its way, nor mistakes a load of the game
-- for the library's own. `step` is 1 when a reload may start, -1 when it answered.
local SessionTypes = require("./SessionTypes")

local function markReload(context: SessionTypes.Context, id: SessionTypes.Id, step: number)
    local count = (context.reloads[id] or 0) + step
    if count > 0 then
        context.reloads[id] = count
    else
        context.reloads[id] = nil
    end
end

return markReload
