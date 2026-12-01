-- Keeps a new value of a slice in a session's memory, and tells nobody: `tellChanged` does.
-- Values are immutable: when the slice freezes its values the new one is deep-frozen, so a change
-- in place raises; only its new tables are frozen, the ones it shares with the old value being
-- frozen already. The slice is a change of the session from here: the next save sends it, and the
-- unlocked mode writes this slice with it (C3).
local SessionTypes = require("../session/SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local warnFastWrites = require("./warnFastWrites")

local function keepSlice(context: SessionTypes.Context, session: SessionTypes.Session, key: string, new: unknown)
    if context.slices.slices[key].freezeValues then
        deepFreeze(new)
    end
    session.data[key] = new
    session.changed[key] = session.revision
    warnFastWrites(context, session)
    local thread = coroutine.running()
    if context.moved[thread] ~= nil then
        context.moved[thread] = true
    end
end

return keepSlice
