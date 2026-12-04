-- A simulated experience for specs and for the tests of a game (requirement A8): data stores in
-- memory that answer at once, any number of servers over them, and one clock that only `advance`
-- moves. Nothing waits for real, so a test of an operation, of a failed save or of a handover
-- between two servers runs in no time and always the same way.
--
-- A call answers inside the call, so a load, a save or a release that needs no wait returns
-- without yielding. What waits (a retry, the poll of a held record, the periodic save) resumes
-- when `advance` reaches its time.
--
-- A key keeps its versions as the bench's fake keeps them (`bench/fakes/createBackend`), after
-- what was measured on the service (requirements section 0): one per UTC hour of the world's
-- clock, holding the last value written in that hour and dated by its first write, and one more
-- for each removal, marked deleted. `listVersions` lists them oldest first on one page, and
-- `versionAt` answers the value of the one current at a time, among those made at least
-- `VERSION_AT_LAG_MS` ago.
local LibraryTypes = require("../libraries/LibraryTypes")
local ServiceTypes = require("../core/services/ServiceTypes")
local TestingFormat = require("./TestingFormat")
local TestingTypes = require("./TestingTypes")
local createPlayersPort = require("./createPlayersPort")
local deepCopy = require("../libraries/deepCopy")
local isStorable = require("../libraries/isStorable")
local resumeThread = require("../libraries/resumeThread")

type Entry = { value: unknown, version: number, created: number, updated: number, userIds: { number } }
type Timer = { at: number, order: number, owner: string, run: () -> () }
-- One version of a key, with the UTC hour of the world's clock it belongs to.
type Kept = { info: ServiceTypes.VersionInfo, value: unknown, hour: number }

-- Unix time of second 0 of a world, so stamps look like dates.
local EPOCH_SECONDS = 1_800_000_000

-- `json` is the JSON encoder the servers hand to the library: a game test in Roblox passes
-- HttpService, so sizes are measured as Roblox measures them. Without it, sizes are estimated.
local function createMemoryWorld(json: ServiceTypes.Json?): TestingTypes.MemoryWorld
    local now = 0
    local order = 0
    local timers: { Timer } = {}
    local entries: { [string]: Entry } = {}
    local versions: { [string]: { Kept } } = {}
    local versionCount = 0
    local failing: { [string]: { TestingTypes.FailWhen } } = {}
    -- Servers that stopped for good, and servers whose threads are held until `thaw`.
    local stopped: { [string]: boolean } = {}
    local frozen: { [string]: boolean } = {}
    -- What one server keeps across its instances, by job id: every call of `server` with an id is
    -- one more instance on that server, as `serverShareOf` gives on Roblox. Its BindToClose callbacks,
    -- its listeners of a restart, and the write window that also numbers the sessions of all its
    -- instances, so two stores of one server never give two sessions the same id.
    local closers: { [string]: { () -> () } } = {}
    local restartListeners: { [string]: { (restartAt: number) -> () } } = {}
    local windows: { [string]: ServiceTypes.WriteWindow } = {}
    -- The players of each server, by job id: one stage for every call of `server` with that id.
    local stages: { [string]: TestingTypes.PlayersStage } = {}
    local outage = false
    local warnings: { string }, failures: { string } = {}, {}
    local logs: { ServiceTypes.LogEvent } = {}
    local counts: { [string]: number } = {}

    local function start(fn: () -> ())
        local thread = coroutine.create(fn)
        local ok, problem = coroutine.resume(thread)
        if not ok then
            table.insert(failures, debug.traceback(thread, tostring(problem)))
        end
    end

    local function later(owner: string, seconds: number, run: () -> ()): Timer
        order += 1
        local timer: Timer = { at = now + math.max(seconds, 0), order = order, owner = owner, run = run }
        table.insert(timers, timer)
        return timer
    end

    local function infoOf(entry: Entry): ServiceTypes.KeyInfo
        return {
            Version = tostring(entry.version),
            CreatedTime = entry.created,
            UpdatedTime = entry.updated,
            GetUserIds = function(_): { number }
                return table.clone(entry.userIds)
            end,
            GetMetadata = function(_): { [string]: unknown }
                return {}
            end,
        }
    end

    -- Fails the call when the test asked for it. Returns true when the failure comes after the write.
    local function faultOf(op: TestingTypes.FailOp, key: string): boolean
        if outage then
            error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
        end
        local name = op .. "/" .. key
        local queue = failing[name]
        local when = if queue then table.remove(queue, 1) else nil
        if when == "before" then
            error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
        end
        return when == "after"
    end

    -- A write or a removal (`value` nil) of a key, in its versions.
    local function keepVersion(path: string, millis: number, value: unknown)
        local list = versions[path] or {}
        versions[path] = list
        local hour = millis // 3_600_000
        local last = list[#list]
        local deleted = value == nil
        versionCount += 1
        local name = string.format("%08d", versionCount)
        if last ~= nil and last.hour == hour and not last.info.IsDeleted and not deleted then
            last.value = deepCopy(value)
            last.info = { Version = name, CreatedTime = last.info.CreatedTime, IsDeleted = false }
        else
            local kept: Kept = {
                info = { Version = name, CreatedTime = millis, IsDeleted = deleted },
                value = deepCopy(value),
                hour = hour,
            }
            table.insert(list, kept)
        end
    end

    -- The service refuses what it cannot store, so a game test meets the refusal a server would
    -- (a string that is not UTF-8 in a value: `serializers.bytes` stores it as a buffer). `put`
    -- does not ask: a test plants there what another writer could have left in a key.
    local function refuseUnstorable(value: unknown)
        if not isStorable(value) then
            error(TestingFormat.ERROR_CANNOT_STORE, 0)
        end
    end

    local function write(path: string, value: unknown, userIds: { number }?)
        local millis = (EPOCH_SECONDS + now) * 1000
        keepVersion(path, millis, value)
        local entry = entries[path]
        if entry == nil then
            entries[path] = { value = deepCopy(value), version = 1, created = millis, updated = millis, userIds = {} }
            entry = entries[path]
        else
            entry.value = deepCopy(value)
            entry.version += 1
            entry.updated = millis
        end
        entry.userIds = userIds or {}
    end

    local function dataStore(storeName: string): ServiceTypes.DataStore
        return {
            UpdateAsync = function(_, key: string, transform: ServiceTypes.Transform): (unknown, ServiceTypes.KeyInfo?)
                local raiseAfter = faultOf("UpdateAsync", key)
                local path = storeName .. "/" .. key
                local entry = entries[path]
                local value, userIds =
                    transform(if entry then deepCopy(entry.value) else nil, if entry then infoOf(entry) else nil)
                if value == nil then
                    return nil, nil
                end
                refuseUnstorable(value)
                write(path, value, userIds)
                if raiseAfter then
                    error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
                end
                return deepCopy(value), infoOf(entries[path])
            end,
            SetAsync = function(_, key: string, value: unknown): string
                faultOf("SetAsync", key)
                refuseUnstorable(value)
                write(storeName .. "/" .. key, value, nil)
                return tostring(entries[storeName .. "/" .. key].version)
            end,
            RemoveAsync = function(_, key: string): (unknown, ServiceTypes.KeyInfo?)
                faultOf("RemoveAsync", key)
                local path = storeName .. "/" .. key
                local entry = entries[path]
                entries[path] = nil
                if entry ~= nil then
                    keepVersion(path, (EPOCH_SECONDS + now) * 1000, nil)
                end
                return if entry then deepCopy(entry.value) else nil, nil
            end,
        }
    end

    local function server(jobId: string): ServiceTypes.Services
        closers[jobId] = closers[jobId] or {}
        restartListeners[jobId] = restartListeners[jobId] or {}
        local window: ServiceTypes.WriteWindow = windows[jobId] or { sent = {}, pausedUntil = 0 }
        windows[jobId] = window
        local stage = stages[jobId] or createPlayersPort(start)
        stages[jobId] = stage
        return {
            dataStores = {
                get = dataStore,
                getFresh = function(storeName: string, key: string): (unknown, ServiceTypes.KeyInfo?)
                    faultOf("GetAsync", key)
                    local entry = entries[storeName .. "/" .. key]
                    if entry == nil then
                        return nil, nil
                    end
                    return deepCopy(entry.value), infoOf(entry)
                end,
                listVersions = function(
                    storeName: string,
                    key: string,
                    minMs: number,
                    maxMs: number
                ): LibraryTypes.Pages<ServiceTypes.VersionInfo>
                    faultOf("ListVersionsAsync", key)
                    local page: { ServiceTypes.VersionInfo } = {}
                    local list: { Kept } = versions[storeName .. "/" .. key] or {}
                    for _, kept in list do
                        local at = kept.info.CreatedTime
                        if (minMs == 0 or at >= minMs) and (maxMs == 0 or at <= maxMs) then
                            table.insert(page, table.clone(kept.info))
                        end
                    end
                    local pages: LibraryTypes.Pages<ServiceTypes.VersionInfo> = {
                        IsFinished = true,
                        GetCurrentPage = function(_): { ServiceTypes.VersionInfo }
                            return page
                        end,
                        AdvanceToNextPageAsync = function(_) end,
                    }
                    return pages
                end,
                -- The value only: no key info, which no caller of the library reads here. A version
                -- made less than `VERSION_AT_LAG_MS` ago is not seen yet, as on the service.
                versionAt = function(storeName: string, key: string, atMs: number): (unknown, ServiceTypes.KeyInfo?)
                    faultOf("GetVersionAtTimeAsync", key)
                    local current: Kept? = nil
                    local list: { Kept } = versions[storeName .. "/" .. key] or {}
                    for _, kept in list do
                        local seenFrom = kept.info.CreatedTime + TestingFormat.VERSION_AT_LAG_MS
                        if kept.info.CreatedTime <= atMs and seenFrom <= (EPOCH_SECONDS + now) * 1000 then
                            current = kept
                        end
                    end
                    if current == nil or current.info.IsDeleted then
                        return nil, nil
                    end
                    return deepCopy(current.value), nil
                end,
            },
            clocks = {
                clock = function(): number
                    return now
                end,
                time = function(): number
                    return EPOCH_SECONDS + now
                end,
            },
            tasks = {
                spawn = start,
                delay = function(seconds: number, fn: () -> ()): () -> ()
                    local timer = later(jobId, seconds, fn)
                    return function()
                        local index = table.find(timers, timer)
                        if index ~= nil then
                            table.remove(timers, index)
                        end
                    end
                end,
                wait = function(seconds: number): number
                    local thread = coroutine.running()
                    local from = now
                    later(jobId, seconds, function()
                        local ok, problem = coroutine.resume(thread)
                        if not ok then
                            table.insert(failures, debug.traceback(thread, tostring(problem)))
                        end
                    end)
                    coroutine.yield()
                    return now - from
                end,
                resume = function(waiter: thread, arrived: boolean)
                    resumeThread(waiter, arrived, function(message: string)
                        table.insert(failures, message)
                    end)
                end,
            },
            server = {
                jobId = jobId,
                placeId = 1234567890,
                build = "test",
                isStudio = false,
                testWorld = true,
                bindToClose = function(callback: () -> ())
                    table.insert(closers[jobId], callback)
                end,
                restartScheduled = function(announced: (restartAt: number) -> ())
                    table.insert(restartListeners[jobId], announced)
                end,
            },
            -- No jitter in a test: every draw is the middle of the range.
            random = {
                next = function(): number
                    return 0.5
                end,
            },
            report = {
                warn = function(message: string)
                    table.insert(warnings, message)
                end,
                fail = function(message: string)
                    table.insert(failures, message)
                end,
                count = function(name: string, amount: number)
                    counts[name] = (counts[name] or 0) + amount
                end,
                log = function(event: ServiceTypes.LogEvent)
                    table.insert(logs, event)
                end,
            },
            json = json,
            writes = window,
            -- Players a spec makes join and leave (`players(jobId)`), for `bindPlayers`.
            players = stage.port,
        }
    end

    local function advance(seconds: number)
        local target = now + seconds
        while true do
            local nextTimer: Timer? = nil
            for _, timer in timers do
                local earlier = nextTimer == nil
                    or timer.at < nextTimer.at
                    or (timer.at == nextTimer.at and timer.order < nextTimer.order)
                if timer.at <= target and earlier and not frozen[timer.owner] then
                    nextTimer = timer
                end
            end
            if nextTimer == nil then
                break
            end
            table.remove(timers, table.find(timers, nextTimer))
            now = math.max(now, nextTimer.at)
            if not stopped[nextTimer.owner] then
                start(nextTimer.run)
            end
        end
        now = target
    end

    return {
        server = server,
        advance = advance,
        players = function(jobId: string): TestingTypes.PlayersStage
            local stage = stages[jobId]
            if stage == nil then
                error(`the world has no server "{jobId}": call server("{jobId}") first`, 0)
            end
            return stage
        end,
        stored = function(storeName: string, key: string): unknown
            local entry = entries[storeName .. "/" .. key]
            return if entry then deepCopy(entry.value) else nil
        end,
        put = function(storeName: string, key: string, value: unknown)
            write(storeName .. "/" .. key, value, nil)
        end,
        failNext = function(op: TestingTypes.FailOp, key: string, when: TestingTypes.FailWhen)
            local name = op .. "/" .. key
            local queue = failing[name] or {}
            failing[name] = queue
            table.insert(queue, when)
        end,
        stop = function(jobId: string)
            stopped[jobId] = true
        end,
        freeze = function(jobId: string)
            frozen[jobId] = true
        end,
        thaw = function(jobId: string)
            frozen[jobId] = nil
        end,
        setOutage = function(down: boolean)
            outage = down
        end,
        close = function(jobId: string)
            local callbacks: { () -> () } = closers[jobId] or {}
            for _, callback in callbacks do
                start(callback)
            end
        end,
        announceRestart = function(jobId: string, seconds: number)
            local listeners: { (restartAt: number) -> () } = restartListeners[jobId] or {}
            for _, announced in listeners do
                start(function()
                    announced(EPOCH_SECONDS + now + seconds)
                end)
            end
        end,
        warnings = warnings,
        failures = failures,
        counts = counts,
        logs = logs,
    }
end

return createMemoryWorld
