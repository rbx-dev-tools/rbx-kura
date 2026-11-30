-- The request budget of one server. A request over the server's rate waits in the queue of its
-- call; a queue holds 30 requests, and the next one fails at once.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")
local createTokenBucket = require("./createTokenBucket")

type Ticket = { id: number }

local function createServerBudget(
    scheduler: SimTypes.Scheduler,
    limits: DataStoreTypes.Limits,
    players: () -> number
): DataStoreTypes.ServerBudget
    local function rate(): number
        return limits.serverBase + limits.serverPerPlayer * players()
    end
    local reads = createTokenBucket(scheduler, rate)
    local writes = createTokenBucket(scheduler, rate)
    local queues: { [string]: { Ticket } } = {}
    local ticketCount = 0

    local function wait(cost: DataStoreTypes.Cost): number
        return math.max(
            if cost.read then reads.secondsUntil(1) else 0,
            if cost.write then writes.secondsUntil(1) else 0
        )
    end

    local function take(cost: DataStoreTypes.Cost)
        if cost.read then
            reads.take(1)
        end
        if cost.write then
            writes.take(1)
        end
    end

    local function acquire(op: string, cost: DataStoreTypes.Cost)
        local queue = queues[op]
        if queue == nil then
            queue = {}
            queues[op] = queue
        end
        if #queue == 0 and wait(cost) == 0 then
            take(cost)
            return
        end
        if #queue >= limits.queueLength then
            local code = DataStoreFormat.QUEUE_FULL_CODE[op] or 301
            error(`{code}: {op} request dropped. Request was throttled, but throttled request queue was full.`, 0)
        end
        ticketCount += 1
        local ticket: Ticket = { id = ticketCount }
        table.insert(queue, ticket)
        -- First in, first out: only the head of the queue may leave it.
        while queue[1] ~= ticket or wait(cost) > 0 do
            scheduler.sleep(math.max(wait(cost), 0.01))
        end
        table.remove(queue, 1)
        take(cost)
    end

    return {
        acquire = acquire,
        queued = function(op: string): number
            local queue = queues[op]
            return if queue then #queue else 0
        end,
    }
end

return createServerBudget
