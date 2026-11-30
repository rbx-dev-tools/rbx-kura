-- Whether a read is served from the server's cache while the key changes on the service, and
-- whether UpdateAsync hands its transform that cached value or the service's.
--
-- The runner writes a rising count to the key from outside the server about once a second. The
-- first read that sees it fills the cache. Two seconds later, inside the 4 seconds a cached value
-- may live, the key is read three ways: plain GetAsync, the value a transform is given (which
-- cancels), and GetAsync with the cache turned off, which is the reference.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local awaitOutside = require("../awaitOutside")
local numberField = require("../../../fakes/numberField")

local measurement: RealTypes.Measurement = {
    name = "updateReadsCache",
    question = "-",
    fake = "a value read or written is served from the cache for up to 4 seconds, to GetAsync and to the "
        .. "first run of a transform",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store, key = context.engine, context.store, RealFormat.OUTSIDE_CACHE_KEY
        local primed = awaitOutside(context, key)
        if primed == nil then
            return { skipped = true, reading = "no write from outside the server was seen", fields = {} }
        end
        engine.wait(2)

        local cachedGet = numberField((store:GetAsync(key)), "n", -1)
        local updateSaw = -1
        store:UpdateAsync(key, function(value: unknown)
            updateSaw = numberField(value, "n", -1)
            return nil
        end)
        local uncachedGet = numberField((engine.getUncached(context.storeName, key)), "n", -1)
        local getAfterUpdate = numberField((store:GetAsync(key)), "n", -1)

        local reading: string
        if uncachedGet <= primed then
            reading = "the key did not move on the service meanwhile: inconclusive"
        elseif cachedGet > primed then
            reading = "GetAsync returned a newer value two seconds after a read: no cache was seen at work"
        elseif updateSaw > primed then
            reading = "GetAsync returned the cached value, and the transform was given a newer one: "
                .. "UpdateAsync reads the service"
        else
            reading = "GetAsync returned the cached value, and so did the transform: UpdateAsync read the cache"
        end
        return {
            reading = reading,
            fields = {
                primed = primed,
                cachedGet = cachedGet,
                updateSaw = updateSaw,
                uncachedGet = uncachedGet,
                getAfterUpdate = getAfterUpdate,
            },
        }
    end,
}

return measurement
