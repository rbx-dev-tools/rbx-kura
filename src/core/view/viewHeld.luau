-- The view of a record this server holds (requirement A17): its memory, with no request. `held`
-- is false: no other server holds it. Each value is already frozen, except where a live game
-- turned the freeze of its slice off (A10): that one is copied and frozen, since a view never
-- shares a value the session may still change in place.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local buildView = require("./buildView")
local deepCopy = require("../../libraries/deepCopy")
local deepFreeze = require("../../libraries/deepFreeze")
local sessionInfo = require("../session/sessionInfo")

local function viewHeld(context: SessionTypes.Context, session: SessionTypes.Session): PlayerDataTypes.View
    local registry = context.slices
    local data: { [string]: unknown } = {}
    for key, entry in registry.slices do
        local value = session.data[key]
        if value ~= nil and not entry.freezeValues then
            value = deepCopy(value)
            deepFreeze(value)
        end
        data[key] = value
    end
    return buildView(registry, true, false, data, sessionInfo(session))
end

return viewHeld
