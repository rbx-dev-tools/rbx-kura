-- The engine of `RealTypes` over a simulated world, so that everything the Roblox server runs
-- (`runOnServer`, the real harness, the measurements) also runs in Lune, where a spec can check it
-- and `lune run conformance -- simulate` can show a whole report without talking to Roblox.
--
-- It is the fake behind another door: a transform cannot hold its call open, so the measurements
-- come out as the fake behaves, not as the service does.
-- JSON and zstd are the fakes' emulation of HttpService and EncodingService.
local DataStoreFormat = require("../fakes/DataStoreFormat")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local RealTypes = require("../conformance/real/RealTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local compressZstd = require("../fakes/compressZstd")
local createFakeTextFilter = require("../fakes/createFakeTextFilter")
local decodeRobloxJson = require("../fakes/decodeRobloxJson")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")

local SERVER = "real"

local function createSimEngine(world: WorldTypes.World, print: (line: string) -> ()): RealTypes.Engine
    local scheduler = world.scheduler

    local function serverOf(): WorldTypes.Server
        return world.findServer(SERVER) or world.addServer(SERVER)
    end

    local function storeOf(name: string): DataStoreTypes.DataStore
        return serverOf().getDataStore(name)
    end

    return {
        getDataStore = storeOf,
        getUncached = function(name: string, key: string): (unknown, DataStoreTypes.KeyInfo?)
            return serverOf().getFresh(name, key)
        end,
        createGetOptions = function(useCache: boolean): DataStoreTypes.GetOptions
            return { UseCache = useCache }
        end,
        createSetOptions = function(metadata: { [string]: unknown }): DataStoreTypes.SetOptions
            return {
                GetMetadata = function(_self: DataStoreTypes.SetOptions): { [string]: unknown }
                    return metadata
                end,
            }
        end,
        listVersions = function(name: string, key: string): { RealTypes.ListedVersion }
            local listed: { RealTypes.ListedVersion } = {}
            for _, version in world.backend.versions(name, key) do
                table.insert(listed, { version = version.version, createdMs = version.createdMs, deleted = false })
            end
            return listed
        end,
        listKeys = function(name: string, prefix: string): { string }
            local listed: { string } = {}
            for _, key in world.backend.keys(name) do
                if string.sub(key, 1, #prefix) == prefix then
                    table.insert(listed, key)
                end
            end
            return listed
        end,
        getVersion = function(name: string, key: string, wanted: string): unknown
            for _, version in world.backend.versions(name, key) do
                if version.version == wanted then
                    return version.value
                end
            end
            return nil
        end,
        budget = function(requestType: string): number
            return math.floor(serverOf().budget.available(requestType))
        end,
        spawn = function(fn: () -> ())
            -- Started at once, as `task.spawn` does, and kept as a thread of the caller.
            local owner = scheduler.owner()
            local ok, message = coroutine.resume(coroutine.create(fn))
            if not ok then
                table.insert(scheduler.failures, { at = scheduler.now(), owner = owner, message = tostring(message) })
            end
        end,
        wait = function(seconds: number)
            scheduler.sleep(seconds)
        end,
        clock = scheduler.now,
        spin = function(_seconds: number) end,
        nowMs = function(): number
            return math.floor((SimFormat.EPOCH_SECONDS + scheduler.now()) * 1000)
        end,
        encode = encodeRobloxJson,
        decode = decodeRobloxJson,
        compressZstd = compressZstd,
        zstdLevels = { DataStoreFormat.ZSTD_LEVEL },
        textFilter = createFakeTextFilter(),
        print = print,
    }
end

return createSimEngine
