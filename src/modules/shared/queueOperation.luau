-- Puts one operation in the queue of its key on this server and starts the send (design 34.4).
local SharedTypes = require("./SharedTypes")
local pumpQueue = require("./pumpQueue")

local function queueOperation(state: SharedTypes.State, key: string, waiting: SharedTypes.Waiting)
    local queue: SharedTypes.Queue? = state.queues[key]
    if queue == nil then
        local created: SharedTypes.Queue =
            { key = key, waiting = {}, sending = false, lastSent = nil, failures = 0, planned = false }
        state.queues[key] = created
        queue = created
    end
    assert(queue ~= nil, "a queue was just made")
    table.insert(queue.waiting, waiting)
    pumpQueue(state, queue)
end

return queueOperation
