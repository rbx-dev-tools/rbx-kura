-- Waits until the runner's writes from outside the server show on `key`, and returns the count the
-- key held when they did, or nil when no outside write came (a run with no runner behind it).
--
-- The read that first sees a value comes more than 4 seconds after the previous read of the key,
-- so it is a read of the service and not of the server's cache: what it returns is what the cache
-- then holds, which the cache measurement relies on.
local RealFormat = require("./RealFormat")
local RealTypes = require("./RealTypes")
local numberField = require("../../fakes/numberField")

local function awaitOutside(context: RealTypes.MeasureContext, key: string): number?
    local engine, store, outside = context.engine, context.store, context.outside
    if outside.tried and not outside.seen then
        return nil
    end
    if not outside.tried then
        outside.tried = true
        -- The store exists from its first write on; the runner's writes may need it to.
        store:SetAsync(RealFormat.OUTSIDE_MARKER_KEY, { n = 0 })
    end

    local waited = 0
    while true do
        local value = store:GetAsync(key)
        if value ~= nil then
            outside.seen = true
            return numberField(value, "n", -1)
        end
        if waited >= RealFormat.OUTSIDE_WAIT_SECONDS then
            return nil
        end
        engine.wait(RealFormat.OUTSIDE_POLL_SECONDS)
        waited += RealFormat.OUTSIDE_POLL_SECONDS
    end
end

return awaitOutside
