-- Binds a system to the sessions of this server (requirement A5): `bind` is called for every
-- session held now and for every session loaded later, and what it returns is called when that
-- session ends, for any reason. Returns the function that stops binding new sessions; the
-- sessions already bound keep their cleanup.
local SessionTypes = require("../session/SessionTypes")

local safeCall = require("../../libraries/safeCall")
local function observe(context: SessionTypes.Context, bind: SessionTypes.Binder): () -> ()
    table.insert(context.binders, bind)
    local ids: { SessionTypes.Id } = {}
    for id in context.held do
        table.insert(ids, id)
    end
    for _, id in ids do
        local session = context.held[id]
        if session ~= nil then
            local caught = safeCall(bind, id)
            local cleanup = if caught.ok then caught.value else nil
            if not caught.ok then
                context.raise(caught.failure.traceback)
            elseif cleanup ~= nil then
                table.insert(session.cleanups, cleanup)
            end
        end
    end
    return function()
        local index = table.find(context.binders, bind)
        if index ~= nil then
            table.remove(context.binders, index)
        end
    end
end

return observe
