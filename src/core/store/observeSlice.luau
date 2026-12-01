-- Watches one slice in every record this server holds (requirement A22): `watch` is called with
-- the slice's value in each record held now, then with each new value (`changed`), and with its
-- value in each record loaded later (`loaded`). A record of a kind that does not hold the slice is
-- skipped. Nothing is called when a session ends: `playerData.observe` tells that. Returns the
-- function that stops both.
--
-- `watch` is game code (A12): it runs through the yield check, as a listener of `changed` and of
-- `loaded` does, and one that raises or yields is reported and stops nothing else.
local SessionTypes = require("../session/SessionTypes")
local addToList = require("../../libraries/addToList")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function observeSlice(
    context: SessionTypes.Context,
    key: string,
    watch: (id: SessionTypes.Id, value: unknown) -> ()
): () -> ()
    local function tell(id: SessionTypes.Id)
        local session = context.held[id]
        local value = if session ~= nil then session.data[key] else nil
        if value == nil then
            return
        end
        local failure = callGame(context.detectYields, watch, id, value)
        if failure ~= nil then
            context.raise(`a watcher of observe of slice "{key}" {failureVerb(failure.kind)}: {failure.traceback}`)
        end
    end

    local ids: { SessionTypes.Id } = {}
    for id in context.held do
        table.insert(ids, id)
    end
    table.sort(ids, function(a: SessionTypes.Id, b: SessionTypes.Id): boolean
        return tostring(a) < tostring(b)
    end)
    for _, id in ids do
        tell(id)
    end
    -- A listener of `changed` and of `loaded` already runs through the yield check.
    local stopChanges = addToList(context.listeners, key, function(id: SessionTypes.Id, new: unknown)
        watch(id, new)
    end)
    local stopLoads = context.signals.loaded.connect(function(id: SessionTypes.Id)
        local session = context.held[id]
        local value = if session ~= nil then session.data[key] else nil
        if value ~= nil then
            watch(id, value)
        end
    end)
    return function()
        stopChanges()
        stopLoads()
    end
end

return observeSlice
