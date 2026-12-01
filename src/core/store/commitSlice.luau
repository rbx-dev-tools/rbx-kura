-- Keeps a new value of a slice in a session's memory and tells the listeners of `changed`, once,
-- synchronously, with the old value and the name of the operation (nil for a plain update)
-- (requirement A5). Values are immutable: when the slice freezes its values the new one is
-- deep-frozen, so a change in place raises; only its new tables are frozen, the ones it shares
-- with the old value being frozen already. A listener runs through the yield check (A12): one
-- that raises or yields is reported, and refuses nothing, since the change has happened.
local SessionTypes = require("../session/SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local runGame = require("../../libraries/runGame")

local function commitSlice(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    old: unknown,
    operation: string?
)
    if context.slices.slices[key].freezeValues then
        deepFreeze(new)
    end
    session.data[key] = new
    -- Sent with the next save, which the unlocked mode writes this slice with (C3).
    session.changed[key] = session.revision
    local listeners = context.listeners[key]
    if listeners ~= nil then
        for _, listener in table.clone(listeners) do
            local failure = runGame(context.detectYields, listener, session.id, new, old, operation)
            if failure ~= nil then
                local how = if failure.kind == "Yielded" then "yielded" else "raised"
                context.raise(`a listener of changed of slice "{key}" {how}: {failure.traceback}`)
            end
        end
    end
end

return commitSlice
