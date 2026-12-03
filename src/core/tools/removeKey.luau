-- Removes the key of a record an erasure fenced (X5). Yields. True when the key is gone, or
-- was: a removal is made again without harm. False when the call failed, gave no answer in time,
-- or the data store port has no `RemoveAsync`.
local NamingTypes = require("../naming/NamingTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local callWithin = require("../../libraries/callWithin")

local function removeKey(context: SessionTypes.Context, name: NamingTypes.Name): boolean
    local services = context.services
    local store = services.dataStores.get(name.store)
    local remove = store.RemoveAsync
    if remove == nil then
        services.report.warn(`the data store port has no RemoveAsync: {name.key} stays fenced and is not removed`)
        return false
    end
    context.budget.spend()
    local answer = callWithin(
        services.tasks.spawn,
        services.tasks.delay,
        services.tasks.resume,
        SessionFormat.CALL_TIMEOUT_SECONDS,
        function(): boolean
            remove(store, name.key)
            return true
        end
    )
    return answer.status == "returned"
end

return removeKey
