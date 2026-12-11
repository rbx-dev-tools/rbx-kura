-- One server's handle on a data store: the port of DataStoreTypes over the shared backend.
--
-- Around each atomic backend operation it adds what a real call has: the request budgets, the
-- injected faults, the latency and the server's read cache. A request travels to the service on a
-- service thread, so once it has left, a frozen or crashed server no longer stops it; the answer
-- travels back on a thread of the server, so a frozen server only sees it when it resumes.
--
-- The cache, as measured on the real service: a value the server read or wrote is served again for
-- a few seconds without a request, at no cost and in no time, to GetAsync and to the first run of
-- an UpdateAsync transform alike. It can be stale: another server may have written the key since.
-- GetAsync with `UseCache = false` goes past it.
--
-- UpdateAsync runs the transform on the cached value when there is one, on a read of the service
-- otherwise, then sends a write that only commits if the key was not written since that value was
-- read; otherwise the transform is run again on the service's value. A transform that returns nil
-- cancels the write. The budgets are drawn once, when the first write is sent: a cancelled call
-- costs nothing and a transform run again costs nothing more, as measured. That a commit after a
-- stale cached read is still conditional was measured too (`staleCacheCommit`, question Q8 of
-- docs/bench.md).
--
-- Which counters a call draws, as run gh-48810381598 measured (`budgetFamilies`, question Q9): the
-- legacy `GetAsync` and `UpdateAsync` counters are one read bucket (`StandardRead`: they read the
-- same at every reading of the run) and `SetIncrementAsync` the write bucket (`StandardWrite`).
-- The fake keeps the three counters and draws both read counters together, so they stay equal: a
-- GetAsync draws a read, a SetAsync or RemoveAsync a write, an UpdateAsync a write, and a read too
-- when its first run read the service rather than its cache (`callCosts` of the same run saw a
-- committing UpdateAsync on a cached key draw the write alone).
--
-- A write hit by `lateCommit` (fake only, no case can make it happen on the real service) raises
-- for its caller like an error, while the write stays on a thread of the service and lands later:
-- possibly after a later write of the same server, which is the late copy of an old write that
-- requirement E2 guards against. An `UpdateAsync` that finds the key moved when it lands runs its
-- transform again on what the key holds then, as the TLA+ platform's "raise and land later" does.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimFormat = require("../sim/SimFormat")
local deepCopy = require("../../src/libraries/deepCopy")
local runTransform = require("./runTransform")
local stableEncode = require("./stableEncode")
local storedSize = require("./storedSize")

type Context = DataStoreTypes.DataStoreContext

type Cached = { value: unknown, info: DataStoreTypes.KeyInfo, writes: number, expires: number }

-- What an UpdateAsync is about to send: the result of its transform, its size, and the write count
-- of the key when the value the transform saw was read.
type Made = {
    sent: unknown,
    userIds: { number }?,
    metadata: { [string]: unknown }?,
    bytes: number,
    writes: number,
}

local READ: DataStoreTypes.Cost = { read = true, write = false }
local WRITE: DataStoreTypes.Cost = { read = false, write = true }
local GET_BUDGET = table.freeze({ "GetAsync", "UpdateAsync" })
local SET_BUDGET = table.freeze({ "SetIncrementAsync" })
local UPDATE_BUDGET = table.freeze({ "SetIncrementAsync" })
local UPDATE_READ_BUDGET = table.freeze({ "GetAsync", "UpdateAsync", "SetIncrementAsync" })

local function createDataStore(context: Context, store: string): DataStoreTypes.DataStore
    local scheduler, backend, faults = context.scheduler, context.backend, context.faults
    local server = context.server
    local cached: { [string]: Cached } = {}

    local function checkKey(key: string)
        if type(key) ~= "string" or key == "" or #key > 50 then
            error(DataStoreFormat.ERROR_KEY_NAME, 0)
        end
    end

    -- Takes the request from the budgets of the server. It waits in the queue of its call when
    -- the server is over its rate, and fails with a throttle code when that queue is full.
    -- A request that waited in the queue is told to `queued`, with how long it waited.
    local function takeServer(op: string, key: string, requestTypes: { string })
        local problem: unknown = nil
        local sentAt = scheduler.now()
        local ok = xpcall(function()
            context.budget.acquire(op, requestTypes)
        end, function(raised: unknown)
            problem = raised
        end)
        if not ok then
            context.throttled(op, store, key, "server")
            error(problem, 0)
        end
        local queued = context.queued
        local waited = scheduler.now() - sentAt
        if queued ~= nil and waited > 0 then
            queued(op, store, key, waited)
        end
    end

    local function takeExperience(op: string, key: string, cost: DataStoreTypes.Cost)
        local exhausted = context.experience.take(cost)
        if exhausted ~= nil then
            context.throttled(op, store, key, "experience")
            -- The text of the code `Standard<Read|Write>ExperienceThrottled`, as Roblox documents it.
            local requestType = if exhausted == "read" then "StandardRead" else "StandardWrite"
            error(`{requestType} request was throttled by experience limits.`, 0)
        end
    end

    -- What the server keeps of a value it just read or wrote. A key that holds nothing is not kept.
    local function remember(key: string, value: unknown, info: DataStoreTypes.KeyInfo?, writes: number)
        local lifetime = context.cache.sampleLifetime(store)
        if value == nil or info == nil or lifetime <= 0 then
            cached[key] = nil
            return
        end
        cached[key] = { value = deepCopy(value), info = info, writes = writes, expires = scheduler.now() + lifetime }
    end

    local function recall(key: string): Cached?
        local entry = cached[key]
        if entry ~= nil and scheduler.now() < entry.expires then
            return entry
        end
        cached[key] = nil
        return nil
    end

    -- The request travels to the service. An injected error fails it there, before any write.
    local function travelOut(op: string, key: string, half: number)
        context.sent.count += 1
        local delay = faults.match("delay", op, server, store, key)
        scheduler.sleep(half + (if delay and delay.seconds then delay.seconds else 0), SimFormat.SERVICE_OWNER)
        local fault = faults.match("error", op, server, store, key)
        if fault ~= nil then
            scheduler.sleep(half, server)
            error(fault.message or DataStoreFormat.ERROR_SERVICE, 0)
        end
    end

    -- The answer travels back. After a commit, an injected error replaces the answer.
    local function travelBack(op: string, key: string, half: number, committed: boolean)
        scheduler.sleep(half, server)
        if committed then
            local fault = faults.match("committedError", op, server, store, key)
            if fault ~= nil then
                error(fault.message or DataStoreFormat.ERROR_SERVICE, 0)
            end
        end
    end

    -- Refuses what a data store cannot keep (`stableEncode` raises on it), and returns the size of
    -- the value as stored, its JSON as the service writes it (`storedSize`).
    local function checkStorable(op: string, key: string, value: unknown): number
        if value == nil then
            error(DataStoreFormat.ERROR_CANNOT_STORE, 0)
        end
        local ok = pcall(stableEncode, value)
        local bytes = if ok then storedSize(value) else nil
        if bytes == nil then
            context.refused(op, store, key)
            error(DataStoreFormat.ERROR_CANNOT_STORE, 0)
        end
        return bytes
    end

    -- Runs one backend write on the service. If the service refuses it, the refusal still has to
    -- travel back before the server sees it.
    local function atService(
        op: string,
        key: string,
        half: number,
        operation: () -> DataStoreTypes.KeyInfo
    ): DataStoreTypes.KeyInfo
        local ok, result = pcall(operation)
        if not ok then
            context.refused(op, store, key)
            scheduler.sleep(half, server)
            error(result, 0)
        end
        return result
    end

    -- A write hit by `lateCommit`: the caller is told the service error once the answer's half of
    -- the round trip has passed, while `land` waits on a thread of the service, which no freeze or
    -- crash of the server stops, and runs `sampleLateness` seconds after the request reached it.
    -- Returns at once when no rule hits.
    local function landLater(op: string, key: string, half: number, land: () -> ())
        local fault = faults.match("lateCommit", op, server, store, key)
        if fault == nil then
            return
        end
        local lateness = faults.sampleLateness()
        scheduler.spawn(SimFormat.SERVICE_OWNER, function()
            scheduler.sleep(lateness, SimFormat.SERVICE_OWNER)
            land()
        end)
        scheduler.sleep(half, server)
        error(fault.message or DataStoreFormat.ERROR_SERVICE, 0)
    end

    -- One write landing late, on the service: a value the service refuses is recorded as refused.
    local function writeLate(op: string, key: string, write: () -> ())
        if not pcall(write) then
            context.refused(op, store, key)
        end
    end

    -- A late UpdateAsync. It commits what its transform returned if the key was not written since
    -- the value that transform saw; otherwise the transform runs again on what the key holds now,
    -- and its result is written, or nothing when it cancels.
    local function landUpdate(key: string, transform: DataStoreTypes.Transform, made: Made, calledAt: number)
        local sent, userIds, metadata, bytes = made.sent, made.userIds, made.metadata, made.bytes
        if backend.writeCount(store, key) ~= made.writes then
            local value, info = backend.read(store, key)
            local result, newIds, newMetadata = runTransform(transform, value, info)
            if result == nil then
                return
            end
            local storable, size = pcall(checkStorable, "UpdateAsync", key, result)
            if not storable then
                return
            end
            sent, userIds, metadata, bytes = deepCopy(result), newIds, newMetadata, size
        end
        writeLate("UpdateAsync", key, function()
            backend.write(store, key, sent, userIds, server, "UpdateAsync", metadata, bytes, calledAt)
        end)
    end

    local self = {}

    -- With `UseCache = false` the cache is not asked: the call is a request like any other, with
    -- its budget, its latency and its faults. What it brings back replaces the cached value, as
    -- any read does (an assumption: the real service was not measured on that point).
    function self.GetAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        options: DataStoreTypes.GetOptions?
    ): (unknown, DataStoreTypes.KeyInfo?)
        checkKey(key)
        local entry = if options ~= nil and options.UseCache == false then nil else recall(key)
        if entry ~= nil then
            return deepCopy(entry.value), entry.info
        end
        takeServer("GetAsync", key, GET_BUDGET)
        takeExperience("GetAsync", key, READ)
        local half = faults.sampleLatency() / 2
        travelOut("GetAsync", key, half)
        local value, info, writes = backend.read(store, key)
        travelBack("GetAsync", key, half, false)
        remember(key, value, info, writes)
        return value, info
    end

    function self.SetAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        value: unknown,
        userIds: { number }?,
        options: DataStoreTypes.SetOptions?
    ): string
        local calledAt = scheduler.now()
        local bytes = checkStorable("SetAsync", key, value)
        checkKey(key)
        -- Serialised at the call: later changes to the caller's table do not reach the service.
        local sent = deepCopy(value)
        local metadata = if options then options:GetMetadata() else nil
        takeServer("SetAsync", key, SET_BUDGET)
        takeExperience("SetAsync", key, WRITE)
        local half = faults.sampleLatency() / 2
        travelOut("SetAsync", key, half)
        landLater("SetAsync", key, half, function()
            writeLate("SetAsync", key, function()
                backend.write(store, key, sent, userIds, server, "SetAsync", metadata, bytes, calledAt)
            end)
        end)
        local info = atService("SetAsync", key, half, function(): DataStoreTypes.KeyInfo
            return backend.write(store, key, sent, userIds, server, "SetAsync", metadata, bytes, calledAt)
        end)
        local writes = backend.writeCount(store, key)
        travelBack("SetAsync", key, half, true)
        remember(key, sent, info, writes)
        return info.Version
    end

    function self.UpdateAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        transform: DataStoreTypes.Transform
    ): (unknown, DataStoreTypes.KeyInfo?)
        local calledAt = scheduler.now()
        checkKey(key)
        local half = faults.sampleLatency() / 4
        local entry = recall(key)
        local value: unknown, info: DataStoreTypes.KeyInfo?, writes = nil, nil, 0
        -- Whether the thread stands at the service, with an answer to bring back.
        local atTheService = false
        -- Whether a request of this call already left the server.
        local travelled = false
        -- Whether its first run read the service: the call then draws a read as well.
        local budget = if entry ~= nil then UPDATE_BUDGET else UPDATE_READ_BUDGET
        if entry ~= nil then
            value, info, writes = deepCopy(entry.value), entry.info, entry.writes
        else
            takeExperience("UpdateAsync", key, READ)
            travelOut("UpdateAsync", key, half)
            atTheService, travelled = true, true
        end

        local charged = false
        while true do
            if atTheService then
                value, info, writes = backend.read(store, key)
                scheduler.sleep(half, server)
                remember(key, value, info, writes)
            end
            -- `rerunTransform`: one run more on a copy of the same value, whose result is dropped.
            if faults.match("rerunTransform", "UpdateAsync", server, store, key) ~= nil then
                runTransform(transform, deepCopy(value), info)
            end
            local result, userIds, metadata = runTransform(transform, value, info)
            if result == nil then
                return nil, nil
            end
            local bytes = checkStorable("UpdateAsync", key, result)
            -- The value is serialised when the transform returns: what the caller does to its
            -- tables while the request travels does not reach the service.
            local sent = deepCopy(result)
            if not charged then
                charged = true
                takeServer("UpdateAsync", key, budget)
                takeExperience("UpdateAsync", key, WRITE)
            end
            if travelled then
                scheduler.sleep(half, SimFormat.SERVICE_OWNER)
            else
                travelOut("UpdateAsync", key, half)
            end
            atTheService, travelled = true, true
            local made: Made = { sent = sent, userIds = userIds, metadata = metadata, bytes = bytes, writes = writes }
            landLater("UpdateAsync", key, half, function()
                landUpdate(key, transform, made, calledAt)
            end)
            if backend.writeCount(store, key) == writes then
                local written = atService("UpdateAsync", key, half, function(): DataStoreTypes.KeyInfo
                    return backend.write(store, key, sent, userIds, server, "UpdateAsync", metadata, bytes, calledAt)
                end)
                local count = backend.writeCount(store, key)
                travelBack("UpdateAsync", key, half, true)
                remember(key, sent, written, count)
                return sent, written
            end
        end
    end

    function self.RemoveAsync(_: DataStoreTypes.DataStore, key: string): (unknown, DataStoreTypes.KeyInfo?)
        checkKey(key)
        takeServer("RemoveAsync", key, SET_BUDGET)
        takeExperience("RemoveAsync", key, WRITE)
        local half = faults.sampleLatency() / 2
        travelOut("RemoveAsync", key, half)
        landLater("RemoveAsync", key, half, function()
            backend.remove(store, key, server)
        end)
        local value, info = backend.remove(store, key, server)
        travelBack("RemoveAsync", key, half, true)
        cached[key] = nil
        return value, info
    end

    return self
end

return createDataStore
