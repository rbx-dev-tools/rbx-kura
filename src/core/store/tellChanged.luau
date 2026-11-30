-- Tells the listeners of `changed` that a slice of a session has a new value, once,
-- synchronously, with the old value and the name of the operation (nil for a plain update)
-- (requirement A5). A listener that throws stops neither the others nor the caller.
local SessionTypes = require("../session/SessionTypes")
local attempt = require("../../libraries/attempt")

local function tellChanged(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    key: string,
    new: unknown,
    old: unknown,
    operation: string?
)
    local listeners = context.listeners[key]
    if listeners ~= nil then
        for _, listener in table.clone(listeners) do
            local problem = attempt(function()
                listener(session.id, new, old, operation)
            end)
            if problem ~= nil then
                context.raise(`changed of slice "{key}": {problem}`)
            end
        end
    end
end

return tellChanged
