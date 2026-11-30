-- Whether the write that passes the 4 MB a key accepts in a minute fails or waits. Three writes of
-- 1.6 MB to one key: the third is over. Each runs in its own thread and is given 25 seconds; one
-- that has not returned by then is reported as waiting, and no further write is sent.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local measureCall = require("../measureCall")

local measurement: RealTypes.Measurement = {
    name = "keyThroughput",
    question = "Q3",
    fake = "the documented 4 MB a minute is not enforced: what happens past it is not known",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store, key = context.engine, context.store, "keyThroughput"
        local chunk = string.rep("x", RealFormat.THROUGHPUT_CHUNK_BYTES)

        local writes: { unknown } = {}
        local last = "every write was accepted: the limit was not reached"
        for index = 1, RealFormat.THROUGHPUT_WRITES do
            local cost: RealTypes.CallCost? = nil
            engine.spawn(function()
                cost = measureCall(engine, function()
                    store:SetAsync(key, { index = index, blob = chunk })
                end)
            end)
            local waited = 0
            while cost == nil and waited < RealFormat.THROUGHPUT_WAIT_SECONDS do
                engine.wait(0.5)
                waited += 0.5
            end
            if cost == nil then
                table.insert(writes, { index = index, waiting = true, seconds = waited })
                last = `write {index} had not returned after {waited} seconds: it waits`
                break
            end
            table.insert(writes, { index = index, cost = cost })
            if not cost.ok then
                last = `write {index} failed after {cost.seconds} seconds`
                break
            end
        end
        return {
            reading = `writing {RealFormat.THROUGHPUT_CHUNK_BYTES} bytes at a time to one key, {last}`,
            fields = { chunkBytes = RealFormat.THROUGHPUT_CHUNK_BYTES, writes = writes },
        }
    end,
}

return measurement
