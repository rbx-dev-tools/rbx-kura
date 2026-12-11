-- Types of the data store conformance suite: the behaviour the fake claims to share with Roblox's
-- real data stores, written as cases that can run against either.
--
-- A case is a plain function over the data store port and this harness. It uses no Lune API and no
-- Roblox API: everything it needs from the runtime (starting a thread, waiting, the service time)
-- comes through the harness, and what only a fake can do (inject a fault, shrink a limit) is an
-- optional capability that the real backend does not provide.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local SpecTypes = require("../spec/SpecTypes")

export type Capability = "faults" | "limits"

export type FaultControl = {
    -- The next call of `op` on `key` fails once: "before" fails it without writing, "after" lets
    -- the write land and then fails the call, "late" fails it while the write is still on its way
    -- and lets it land later.
    failNext: (op: string, key: string, when: DataStoreTypes.FailWhen) -> (),
}

-- HttpService and EncodingService, for the cases that look at how a value is encoded.
export type Encoding = {
    -- `HttpService:JSONEncode` and `JSONDecode`.
    encodeJson: (value: unknown) -> string,
    decodeJson: (text: string) -> unknown,
    -- `EncodingService:CompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd, level)`. Raises on a
    -- level it refuses.
    compressZstd: (bytes: buffer, level: number) -> buffer,
    -- The levels worth comparing with: every level on the real engine, the one emulated on a fake.
    levels: { number },
}

export type Harness = {
    -- A handle on the test store for an independent caller. On the fake, each caller name is its
    -- own server; on the real service, every caller is the one server running the suite.
    store: (caller: string) -> DataStoreTypes.DataStore,
    -- A key that no other case and no earlier run uses.
    key: (name: string) -> string,
    -- Starts `fn` at once in its own thread (Roblox: `task.spawn`).
    spawn: (fn: () -> ()) -> (),
    -- Waits (Roblox: `task.wait`). On the fake, the time is virtual and costs nothing.
    wait: (seconds: number) -> (),
    -- Milliseconds since the Unix epoch, as close to the service clock as the runtime can tell.
    serviceMs: () -> number,
    -- Another store of this run, one of several a case may use (`index` from 1 to 20): what a game
    -- with a store per player has (requirement N7). Each caller is the server of `store`.
    otherStore: (caller: string, index: number) -> DataStoreTypes.DataStore,
    -- The names of the keys of that store that start with `prefix` (Roblox: every page of
    -- `ListKeysAsync`).
    listKeys: (index: number, prefix: string) -> { string },
    -- Every version the key still has, oldest first (Roblox: `ListVersionsAsync` and
    -- `GetVersionAsync`, paged by the harness).
    versions: (key: string) -> { DataStoreTypes.VersionInfo },
    -- The options of a `SetAsync` that attaches metadata to the key (Roblox: a DataStoreSetOptions).
    setOptions: (metadata: { [string]: unknown }) -> DataStoreTypes.SetOptions,
    -- The options of a `GetAsync` that says whether the server's cache may answer (Roblox: a
    -- DataStoreGetOptions with `UseCache`).
    getOptions: (useCache: boolean) -> DataStoreTypes.GetOptions,
    encoding: Encoding,
    -- Reports one measure of the case, whatever its outcome: on the real service, a line of the
    -- report; on a fake, nothing.
    note: (text: string) -> (),
    -- Only on a fake.
    faults: FaultControl?,
    -- Only when the harness runs with limits small enough to reach: what they are.
    limits: DataStoreTypes.Limits?,
}

export type Case = {
    name: string,
    -- Capabilities the case cannot run without.
    needs: { Capability },
    -- True when the case waits a long real time on the real service (an hour boundary, a minute).
    slow: boolean,
    run: (harness: Harness, expect: SpecTypes.Expect) -> (),
}

return nil
