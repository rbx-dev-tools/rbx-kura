-- The engine of `RealTypes` over a simulated world, so that everything the Roblox server runs
-- (`runOnServer`, the real harness, the measurements) also runs in Lune, where a spec can check it
-- and `lune run conformance -- simulate` can show a whole report without talking to Roblox.
--
-- It is the fake behind another door: the request budgets read a constant and a transform cannot
-- hold its call open, so the measurements come out as the fake behaves, not as the service does.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local RealTypes = require("../conformance/real/RealTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")

local SERVER = "real"
local BUDGET = 60

local function createSimEngine(
    world: WorldTypes.World,
    encode: (value: unknown) -> string,
    print: (line: string) -> ()
): RealTypes.Engine
    local scheduler = world.scheduler

    local function storeOf(name: string): DataStoreTypes.DataStore
        local server = world.findServer(SERVER) or world.addServer(SERVER)
        return server.getDataStore(name)
    end

    return {
        getDataStore = storeOf,
        getUncached = function(name: string, key: string): (unknown, DataStoreTypes.KeyInfo?)
            return storeOf(name):GetAsync(key)
        end,
        setWithMetadata = function(
            name: string,
            key: string,
            value: unknown,
            userIds: { number },
            _metadata: { [string]: unknown }
        ): string
            return storeOf(name):SetAsync(key, value, userIds)
        end,
        listVersions = function(name: string, key: string): { RealTypes.ListedVersion }
            local listed: { RealTypes.ListedVersion } = {}
            for _, version in world.backend.versions(name, key) do
                table.insert(listed, { version = version.version, createdMs = version.createdMs, deleted = false })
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
        budget = function(_requestType: string): number
            return BUDGET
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
        encode = encode,
        print = print,
    }
end

return createSimEngine
