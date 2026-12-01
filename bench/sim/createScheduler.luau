-- Virtual time and a seeded interleaving of every yield point.
--
-- Every simulated thread is a coroutine that belongs to an owner: a server, the Roblox services or
-- the scenario director. A thread yields by sleeping; the scheduler wakes the earliest sleeper, and
-- among sleepers due at the same instant a seeded draw picks. Time jumps straight to the next wake,
-- so an hour of scenario costs only its events, and the same seed replays the same order exactly.
--
-- A sleep is a plain `coroutine.yield` after the wake is registered. So a thread that library code
-- resumed itself with `coroutine.resume`, and that then waits, hands control back to its resumer and
-- is woken by the scheduler later, as the engine does.
--
-- Freezing an owner holds its wakes; thawing makes the overdue ones due at once, in a seeded random
-- order. Killing an owner drops its wakes for good. Idea of the grouped scheduler taken from
-- KeepBlox's test bench (MIT), which can drop a group but not suspend and resume it.
local SimFormat = require("./SimFormat")
local SimTypes = require("./SimTypes")
local createHeap = require("./createHeap")

type Wake = {
    owner: string,
    co: thread,
    -- Set for a sleep: the wake only counts if the thread is still in that same sleep.
    token: number?,
    -- Opaque arguments of a thread start, forwarded as they came.
    args: { any }?,
    argCount: number,
}

local function createScheduler(random: SimTypes.Prng): SimTypes.Scheduler
    -- The cast names the item type: the new solver does not infer a generic from the annotation of
    -- the variable its result goes to, and gives `Heap<unknown>`.
    local heap = createHeap() :: createHeap.Heap<Wake>
    local now = 0
    local seq = 0
    local steps = 0
    local current = SimFormat.NO_OWNER
    local failures: { SimTypes.Failure } = {}
    local frozen: { [string]: boolean } = {}
    local dead: { [string]: boolean } = {}
    local held: { [string]: { createHeap.Entry<Wake> } } = {}
    -- Keyed by thread only for lookup, never iterated, so thread addresses cannot change the order.
    local sleeping: { [thread]: number } = {}
    local cancelled: { [thread]: boolean } = {}
    setmetatable(sleeping, { __mode = "k" })
    setmetatable(cancelled, { __mode = "k" })

    local function push(at: number, wake: Wake)
        seq += 1
        heap.push({ at = at, tie = random.next(), seq = seq, item = wake })
    end

    local function spawn(owner: string, fn: (...any) -> (), ...: any): thread
        local co = coroutine.create(fn)
        push(now, { owner = owner, co = co, args = { ... }, argCount = select("#", ...) })
        return co
    end

    local function schedule(owner: string, delay: number, co: thread, ...: any)
        push(now + delay, { owner = owner, co = co, args = { ... }, argCount = select("#", ...) })
    end

    local function sleep(seconds: number, owner: string?): number
        local co = coroutine.running()
        local who = owner or current
        local started = now
        seq += 1
        local token = seq
        sleeping[co] = token
        if not dead[who] then
            push(now + math.max(seconds, 0), { owner = who, co = co, token = token, argCount = 0 })
        end
        -- Someone else may resume this thread (a library resuming a thread it parked); only the
        -- scheduler's own wake, recognised by its marker, ends the sleep.
        local woken: unknown = nil
        while woken ~= token do
            woken = coroutine.yield()
        end
        return now - started
    end

    local function resume(wake: Wake)
        if cancelled[wake.co] or coroutine.status(wake.co) ~= "suspended" then
            return
        end
        local ok: boolean, message: unknown
        if wake.token ~= nil then
            if sleeping[wake.co] ~= wake.token then
                return
            end
            sleeping[wake.co] = nil
            current = wake.owner
            ok, message = coroutine.resume(wake.co, wake.token)
        else
            current = wake.owner
            local args = wake.args or {}
            ok, message = coroutine.resume(wake.co, table.unpack(args, 1, wake.argCount))
        end
        current = SimFormat.NO_OWNER
        if not ok then
            table.insert(failures, {
                at = now,
                owner = wake.owner,
                message = debug.traceback(wake.co, tostring(message)),
            })
        end
    end

    local function run(untilTime: number?, guard: (() -> ())?)
        while true do
            local top = heap.peek()
            if top == nil or (untilTime ~= nil and top.at > untilTime) then
                break
            end
            heap.pop()
            local wake = top.item
            now = math.max(now, top.at)
            if not dead[wake.owner] then
                if frozen[wake.owner] then
                    table.insert(held[wake.owner], top)
                else
                    steps += 1
                    assert(
                        steps < SimFormat.MAX_STEPS,
                        "the scheduler made too many steps: a thread never lets time move"
                    )
                    if guard ~= nil and steps % SimFormat.GUARD_STEPS == 0 then
                        guard()
                    end
                    resume(wake)
                end
            end
        end
        if untilTime ~= nil and now < untilTime then
            now = untilTime
        end
    end

    return {
        now = function(): number
            return now
        end,
        owner = function(): string
            return current
        end,
        spawn = spawn,
        schedule = schedule,
        sleep = sleep,
        cancel = function(co: thread)
            cancelled[co] = true
        end,
        freeze = function(owner: string)
            if not frozen[owner] and not dead[owner] then
                frozen[owner] = true
                held[owner] = {}
            end
        end,
        thaw = function(owner: string)
            if not frozen[owner] then
                return
            end
            frozen[owner] = nil
            local waiting = held[owner]
            held[owner] = nil
            for _, entry in waiting do
                push(math.max(entry.at, now), entry.item)
            end
        end,
        kill = function(owner: string)
            dead[owner] = true
            frozen[owner] = nil
            held[owner] = nil
        end,
        isFrozen = function(owner: string): boolean
            return frozen[owner] == true
        end,
        isDead = function(owner: string): boolean
            return dead[owner] == true
        end,
        run = run,
        failures = failures,
        steps = function(): number
            return steps
        end,
    }
end

return createScheduler
