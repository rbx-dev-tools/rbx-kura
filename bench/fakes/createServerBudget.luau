-- The request budgets of one server, one per request type. A request over the server's rate waits
-- in the queue of its call; a queue holds 30 requests, and the next one fails at once.
--
-- A budget starts with two minutes of its rate (120 for a server with no player, as measured on the
-- real service) and refills at the rate.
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
    local buckets: { [string]: DataStoreTypes.TokenBucket } = {}
    for _, requestType in DataStoreFormat.REQUEST_TYPES do
        buckets[requestType] = createTokenBucket(scheduler, rate, limits.serverStartMinutes, limits.serverCapMinutes)
    end
    local queues: { [string]: { Ticket } } = {}
    local ticketCount = 0

    local function bucketOf(requestType: string): DataStoreTypes.TokenBucket
        local bucket = buckets[requestType]
        if bucket == nil then
            error(`no request budget named {requestType}`, 2)
        end
        return bucket
    end

    local function wait(requestTypes: { string }): number
        local longest = 0
        for _, requestType in requestTypes do
            longest = math.max(longest, bucketOf(requestType).secondsUntil(1))
        end
        return longest
    end

    local function take(requestTypes: { string })
        for _, requestType in requestTypes do
            bucketOf(requestType).take(1)
        end
    end

    local function acquire(op: string, requestTypes: { string })
        local queue = queues[op]
        if queue == nil then
            queue = {}
            queues[op] = queue
        end
        if #queue == 0 and wait(requestTypes) == 0 then
            take(requestTypes)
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
        while queue[1] ~= ticket or wait(requestTypes) > 0 do
            scheduler.sleep(math.max(wait(requestTypes), 0.01))
        end
        table.remove(queue, 1)
        take(requestTypes)
    end

    return {
        acquire = acquire,
        queued = function(op: string): number
            local queue = queues[op]
            return if queue then #queue else 0
        end,
        available = function(requestType: string): number
            return bucketOf(requestType).available()
        end,
    }
end

return createServerBudget
