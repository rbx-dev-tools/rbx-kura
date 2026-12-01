-- Keeps a new value of a slice in a session's memory and tells the listeners of `changed`, once,
-- synchronously, with the old value and the name of the operation (nil for a plain update)
-- (requirement A5). Values are immutable: with `freezeValues` the new one is deep-frozen, so a
-- change in place raises.
local SessionTypes = require("../session/SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local safeRun = require("../../libraries/safeRun")

local function commitSlice(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    old: unknown,
    operation: string?
)
    if context.freezeValues then
        deepFreeze(new)
    end
    session.data[key] = new
    -- Sent with the next save, which the unlocked mode writes this slice with (C3).
    session.changed[key] = session.revision
    local listeners = context.listeners[key]
    if listeners ~= nil then
        for _, listener in table.clone(listeners) do
            local failure = safeRun(function()
                listener(session.id, new, old, operation)
            end)
            if failure ~= nil then
                context.raise(`changed of slice "{key}": {failure.traceback}`)
            end
        end
    end
end

return commitSlice
