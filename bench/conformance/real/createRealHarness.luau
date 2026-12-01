-- The conformance harness over a real Roblox server. Every caller is the one server running the
-- suite; the keys are the case's own names, since the store belongs to this run alone; there are
-- no faults to inject and no limits small enough to reach.
local ConformanceTypes = require("../ConformanceTypes")
local DataStoreTypes = require("../../fakes/DataStoreTypes")
local RealTypes = require("./RealTypes")
local createRecordingStore = require("./createRecordingStore")

local function createRealHarness(
    engine: RealTypes.Engine,
    store: string,
    -- The name of another store of the run, by its index (`ownStoreName`).
    otherName: (index: number) -> string,
    note: (op: string, message: string) -> (),
    say: (text: string) -> ()
): ConformanceTypes.Harness
    local handle = createRecordingStore(engine.getDataStore(store), note)

    return {
        store = function(_caller: string): DataStoreTypes.DataStore
            return handle
        end,
        otherStore = function(_caller: string, index: number): DataStoreTypes.DataStore
            return createRecordingStore(engine.getDataStore(otherName(index)), note)
        end,
        listKeys = function(index: number, prefix: string): { string }
            return engine.listKeys(otherName(index), prefix)
        end,
        key = function(name: string): string
            return name
        end,
        spawn = engine.spawn,
        wait = engine.wait,
        serviceMs = engine.nowMs,
        versions = function(key: string): { DataStoreTypes.VersionInfo }
            local versions: { DataStoreTypes.VersionInfo } = {}
            for _, listed in engine.listVersions(store, key) do
                if not listed.deleted then
                    table.insert(versions, {
                        version = listed.version,
                        createdMs = listed.createdMs,
                        value = engine.getVersion(store, key, listed.version),
                    })
                end
            end
            return versions
        end,
        setOptions = engine.createSetOptions,
        getOptions = engine.createGetOptions,
        encoding = {
            encodeJson = engine.encode,
            decodeJson = engine.decode,
            compressZstd = engine.compressZstd,
            levels = engine.zstdLevels,
        },
        note = say,
        faults = nil,
        limits = nil,
    }
end

return createRealHarness
