-- Keeps a new value of a slice in a session's memory, and tells nobody: `tellChanged` does.
-- Values are immutable: with `freezeValues` the new one is deep-frozen, so a change in place
-- raises.
local SessionTypes = require("../session/SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")

local function keepSlice(context: SessionTypes.Context, session: SessionTypes.Session, key: string, new: unknown)
    if context.freezeValues then
        deepFreeze(new)
    end
    session.data[key] = new
end

return keepSlice
