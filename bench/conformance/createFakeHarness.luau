-- The conformance harness over the fake data stores of one simulated world. Each caller name is its
-- own simulated server; faults are injected through the world; `limits` is only announced when the
-- world was built with limits small enough for a case to reach.
-- JSON and zstd are the fakes' emulation of HttpService and EncodingService; notes go nowhere.
local ConformanceTypes = require("./ConformanceTypes")
local DataStoreFormat = require("../fakes/DataStoreFormat")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local compressZstd = require("../fakes/compressZstd")
local decodeRobloxJson = require("../fakes/decodeRobloxJson")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")

local STORE = "Conformance"

local function createFakeHarness(world: WorldTypes.World, limits: DataStoreTypes.Limits?): ConformanceTypes.Harness
    local scheduler = world.scheduler

    local function serverOf(caller: string): WorldTypes.Server
        return world.findServer(caller) or world.addServer(caller)
    end

    return {
        store = function(caller: string): DataStoreTypes.DataStore
            return serverOf(caller).getDataStore(STORE)
        end,
        otherStore = function(caller: string, index: number): DataStoreTypes.DataStore
            return serverOf(caller).getDataStore(`{STORE}.own{index}`)
        end,
        listKeys = function(index: number, prefix: string): { string }
            local listed: { string } = {}
            for _, key in world.backend.keys(`{STORE}.own{index}`) do
                if string.sub(key, 1, #prefix) == prefix then
                    table.insert(listed, key)
                end
            end
            return listed
        end,
        key = function(name: string): string
            return name
        end,
        spawn = function(fn: () -> ())
            -- Started at once, as `task.spawn` does, and kept as a thread of the caller.
            local owner = scheduler.owner()
            local co = coroutine.create(fn)
            local ok, message = coroutine.resume(co)
            if not ok then
                table.insert(scheduler.failures, { at = scheduler.now(), owner = owner, message = tostring(message) })
            end
        end,
        wait = function(seconds: number)
            scheduler.sleep(seconds)
        end,
        serviceMs = function(): number
            return math.floor((SimFormat.EPOCH_SECONDS + scheduler.now()) * 1000)
        end,
        versions = function(key: string): { DataStoreTypes.VersionInfo }
            return world.backend.versions(STORE, key)
        end,
        setOptions = function(metadata: { [string]: unknown }): DataStoreTypes.SetOptions
            return {
                GetMetadata = function(_self: DataStoreTypes.SetOptions): { [string]: unknown }
                    return metadata
                end,
            }
        end,
        getOptions = function(useCache: boolean): DataStoreTypes.GetOptions
            return { UseCache = useCache }
        end,
        encoding = {
            encodeJson = encodeRobloxJson,
            decodeJson = decodeRobloxJson,
            compressZstd = compressZstd,
            levels = { DataStoreFormat.ZSTD_LEVEL },
        },
        note = function(_text: string) end,
        faults = { failNext = world.faults.failNext },
        limits = limits,
    }
end

return createFakeHarness
