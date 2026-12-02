-- Sends what waits for one shared key on this server (design 34.4): one write in flight per key,
-- the next one `flushSeconds` after the previous one left, with everything that waits then. The
-- first operation on a quiet key leaves at once. A call that raised keeps its operations, marks
-- them as possibly sent, and is tried again after a back-off; one that answered settles each
-- operation (`settleWaiting`) and keeps what the key held for `read`. Never yields: the send runs
-- in a thread of its own.
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local ViewFormat = require("../../core/view/ViewFormat")
local nextBackoff = require("../../libraries/nextBackoff")
local readSharedKey = require("./readSharedKey")
local rememberKey = require("./rememberKey")
local safeCall = require("../../libraries/safeCall")
local settleWaiting = require("./settleWaiting")
local sharedTransform = require("./sharedTransform")

-- Waits while the server's write budget is under the floor the saves of its sessions need (E3).
local function waitForBudget(state: SharedTypes.State)
    local services = state.host.services
    local budget = services.budget
    if budget == nil then
        return
    end
    local waited = 0
    while
        not state.closing
        and waited < SharedFormat.RETRY_LAST_SECONDS
        and (
            budget.available("UpdateAsync") < ViewFormat.BUDGET_FLOOR
            or budget.available("SetIncrementAsync") < ViewFormat.BUDGET_FLOOR
        )
    do
        waited += services.tasks.wait(1)
    end
end

local pumpQueue: (state: SharedTypes.State, queue: SharedTypes.Queue) -> ()

local function send(state: SharedTypes.State, queue: SharedTypes.Queue)
    local services = state.host.services
    queue.sending = true
    waitForBudget(state)
    local leaving = table.clone(queue.waiting)
    local sent: { SharedTypes.Sent } = {}
    for _, waiting in leaving do
        waiting.sent.ack = state.acks[waiting.sent.writer] or 0
        table.insert(sent, waiting.sent)
    end
    queue.lastSent = services.clocks.clock()
    local answers: { [string]: SharedTypes.Answer }? = nil
    local wrote: SharedTypes.Stored? = nil
    local read: SharedTypes.Stored? = nil
    local store = services.dataStores.get(state.store)
    local failure = safeCall(function()
        store:UpdateAsync(
            state.keyOf(queue.key),
            function(value: unknown): (unknown, { number }?, { [string]: unknown }?)
                read = readSharedKey(value)
                local new, given = sharedTransform(value, sent, state.rules)
                answers, wrote = given, new
                return new, nil, nil
            end
        )
    end)
    for _, operation in sent do
        operation.retry = true
    end
    local given = answers
    if failure ~= nil or given == nil then
        queue.failures += 1
        services.report.count("SharedSendFailed", 1)
    else
        queue.failures = 0
        local held = wrote or read
        if held then
            rememberKey(state, queue.key, held)
        end
        local left: { SharedTypes.Waiting } = {}
        for _, waiting in queue.waiting do
            if table.find(leaving, waiting) == nil then
                table.insert(left, waiting)
            end
        end
        queue.waiting = left
        for _, waiting in leaving do
            local answer = given[`{waiting.sent.writer}#{waiting.sent.seq}`]
            if answer ~= nil then
                settleWaiting(state, waiting, answer)
            end
        end
    end
    queue.sending = false
    pumpQueue(state, queue)
end

function pumpQueue(state: SharedTypes.State, queue: SharedTypes.Queue)
    if queue.sending or queue.planned or #queue.waiting == 0 then
        return
    end
    local services = state.host.services
    local now = services.clocks.clock()
    local delay = 0
    if queue.failures > 0 then
        delay = nextBackoff(
            SharedFormat.RETRY_SECONDS,
            SharedFormat.RETRY_LAST_SECONDS,
            queue.failures,
            SharedFormat.RETRY_JITTER,
            services.random.next()
        )
    elseif queue.lastSent ~= nil and not state.closing then
        delay = math.max(0, queue.lastSent + state.limits.flushSeconds - now)
    end
    queue.planned = true
    local function go()
        queue.planned = false
        send(state, queue)
    end
    if delay <= 0 then
        services.tasks.spawn(go)
    else
        services.tasks.delay(delay, go)
    end
end

return pumpQueue
