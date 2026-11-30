-- One server's handle on a data store: the port of DataStoreTypes over the shared backend.
--
-- Around each atomic backend operation it adds what a real call has: the request budgets, the
-- injected faults and the latency. A request travels to the service on a service thread, so once it
-- has left, a frozen or crashed server no longer stops it; the answer travels back on a thread of
-- the server, so a frozen server only sees it when it resumes.
--
-- UpdateAsync is a read, the transform run on the server, then a write that only commits if the key
-- was not written meanwhile; otherwise the transform is run again on the new value. A transform that
-- returns nil cancels the write.
local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local deepCopy = require("./deepCopy")
local stableEncode = require("./stableEncode")

export type Context = {
    scheduler: SimTypes.Scheduler,
    backend: DataStoreTypes.Backend,
    faults: DataStoreTypes.Faults,
    experience: DataStoreTypes.ExperienceBudget,
    budget: DataStoreTypes.ServerBudget,
    server: string,
}

local READ: DataStoreTypes.Cost = table.freeze({ read = true, write = false })
local WRITE: DataStoreTypes.Cost = table.freeze({ read = false, write = true })
local BOTH: DataStoreTypes.Cost = table.freeze({ read = true, write = true })

local function createDataStore(context: Context, store: string): DataStoreTypes.DataStore
    local scheduler, backend, faults = context.scheduler, context.backend, context.faults
    local server = context.server

    local function admit(op: string, key: string, cost: DataStoreTypes.Cost)
        if type(key) ~= "string" or key == "" or #key > 50 then
            error(DataStoreFormat.ERROR_KEY_NAME, 0)
        end
        context.budget.acquire(op, cost)
        local exhausted = context.experience.take(cost)
        if exhausted ~= nil then
            error(`{op}: {exhausted} request was throttled by experience limits.`, 0)
        end
    end

    -- The request travels to the service. An injected error fails it there, before any write.
    local function travelOut(op: string, key: string, half: number)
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

    local function checkStorable(value: unknown)
        if value == nil then
            error(DataStoreFormat.ERROR_CANNOT_STORE, 0)
        end
        local ok = pcall(stableEncode, value)
        if not ok then
            error(DataStoreFormat.ERROR_CANNOT_STORE, 0)
        end
    end

    -- Runs one backend write on the service. If the service refuses it, the refusal still has to
    -- travel back before the server sees it.
    local function atService(half: number, operation: () -> DataStoreTypes.KeyInfo): DataStoreTypes.KeyInfo
        local ok, result = pcall(operation)
        if not ok then
            scheduler.sleep(half, server)
            error(result, 0)
        end
        return result
    end

    local self = {}

    function self.GetAsync(_: DataStoreTypes.DataStore, key: string): (unknown, DataStoreTypes.KeyInfo?)
        admit("GetAsync", key, READ)
        local half = faults.sampleLatency() / 2
        travelOut("GetAsync", key, half)
        local value, info = backend.read(store, key)
        travelBack("GetAsync", key, half, false)
        return value, info
    end

    function self.SetAsync(_: DataStoreTypes.DataStore, key: string, value: unknown, userIds: { number }?): string
        checkStorable(value)
        -- Serialised at the call: later changes to the caller's table do not reach the service.
        local sent = deepCopy(value)
        admit("SetAsync", key, WRITE)
        local half = faults.sampleLatency() / 2
        travelOut("SetAsync", key, half)
        local info = atService(half, function(): DataStoreTypes.KeyInfo
            return backend.write(store, key, sent, userIds, server, "SetAsync")
        end)
        travelBack("SetAsync", key, half, true)
        return info.Version
    end

    function self.UpdateAsync(
        _: DataStoreTypes.DataStore,
        key: string,
        transform: DataStoreTypes.Transform
    ): (unknown, DataStoreTypes.KeyInfo?)
        admit("UpdateAsync", key, BOTH)
        local half = faults.sampleLatency() / 4
        travelOut("UpdateAsync", key, half)
        while true do
            local value, info, writes = backend.read(store, key)
            scheduler.sleep(half, server)
            -- A transform that throws or yields cancels the write without an error and is not run
            -- again, as KeepBlox's bench measured on the real service. It runs in its own thread so a
            -- yield is seen instead of suspending the call.
            local thread = coroutine.create(transform)
            local ok, result, userIds = coroutine.resume(thread, value, info)
            if not ok or coroutine.status(thread) ~= "dead" or result == nil then
                return nil, nil
            end
            checkStorable(result)
            -- The value is serialised when the transform returns: what the caller does to its
            -- tables while the request travels does not reach the service.
            local sent = deepCopy(result)
            scheduler.sleep(half, SimFormat.SERVICE_OWNER)
            if backend.writeCount(store, key) == writes then
                local written = atService(half, function(): DataStoreTypes.KeyInfo
                    return backend.write(store, key, sent, userIds, server, "UpdateAsync")
                end)
                travelBack("UpdateAsync", key, half, true)
                return sent, written
            end
        end
    end

    function self.RemoveAsync(_: DataStoreTypes.DataStore, key: string): (unknown, DataStoreTypes.KeyInfo?)
        admit("RemoveAsync", key, WRITE)
        local half = faults.sampleLatency() / 2
        travelOut("RemoveAsync", key, half)
        local value, info = backend.remove(store, key, server)
        travelBack("RemoveAsync", key, half, true)
        return value, info
    end

    return self
end

return createDataStore
