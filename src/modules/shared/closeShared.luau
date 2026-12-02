-- What a shutdown does with the operations that wait on this server (design 34.6): sends them at
-- once, past `flushSeconds`, and waits for the queues to empty, within `CLOSE_SECONDS`. The
-- releases that follow write the intents still waiting into the players' records.
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local pumpQueue = require("./pumpQueue")

local function waiting(state: SharedTypes.State): boolean
    for _, queue in state.queues do
        if #queue.waiting > 0 then
            return true
        end
    end
    return false
end

local function closeShared(state: SharedTypes.State)
    state.closing = true
    for _, queue in state.queues do
        pumpQueue(state, queue)
    end
    local tasks = state.host.services.tasks
    local waited = 0
    while waiting(state) and waited < SharedFormat.CLOSE_SECONDS do
        waited += tasks.wait(0.25)
    end
end

return closeShared
