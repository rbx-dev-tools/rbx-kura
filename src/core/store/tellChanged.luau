-- Tells the listeners of `changed` that a slice of a session has a new value, once,
-- synchronously, with the old value, and the name and the arguments of the operation (both nil
-- for a plain update) (requirements A5, A22). A listener runs through the yield check (A12): one
-- that raises or yields is reported, and stops neither the others nor the caller, since the change
-- has happened.
local SessionTypes = require("../session/SessionTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function tellChanged(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    old: unknown,
    operation: string?,
    args: unknown
)
    local listeners = context.listeners[key]
    if listeners ~= nil then
        for _, listener in table.clone(listeners) do
            local failure = callGame(context.detectYields, listener, session.id, new, old, operation, args)
            if failure ~= nil then
                context.raise(`a listener of changed of slice "{key}" {failureVerb(failure.kind)}: {failure.traceback}`)
            end
        end
    end
end

return tellChanged
