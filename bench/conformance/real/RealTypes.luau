-- Types of the conformance suite's run on a real Roblox server: the engine it needs, what it
-- measures and the records it sends back.
--
-- Nothing here names a Roblox API. The script of the Luau execution task (`bench/cloud/task`) builds
-- the `Engine` from the real services and hands it over, so every module of this folder is plain
-- Luau, analysed like the rest of the bench, and runs in Lune on a simulated engine as well.
local DataStoreTypes = require("../../fakes/DataStoreTypes")
local PlayerTextTypes = require("../../../src/modules/playerText/PlayerTextTypes")

-- One entry of `ListVersionsAsync`.
export type ListedVersion = { version: string, createdMs: number, deleted: boolean }

export type Engine = {
    -- `DataStoreService:GetDataStore(name)`.
    getDataStore: (name: string) -> DataStoreTypes.DataStore,
    -- `GetAsync` with `DataStoreGetOptions.UseCache = false`.
    getUncached: (name: string, key: string) -> (unknown, DataStoreTypes.KeyInfo?),
    -- A `DataStoreGetOptions` with that `UseCache`.
    createGetOptions: (useCache: boolean) -> DataStoreTypes.GetOptions,
    -- A `DataStoreSetOptions` holding the metadata.
    createSetOptions: (metadata: { [string]: unknown }) -> DataStoreTypes.SetOptions,
    -- Every page of `ListVersionsAsync`, oldest first.
    listVersions: (name: string, key: string) -> { ListedVersion },
    -- The names of the keys of a store that start with `prefix`, every page of `ListKeysAsync`.
    listKeys: (name: string, prefix: string) -> { string },
    -- The value of `GetVersionAsync`.
    getVersion: (name: string, key: string, version: string) -> unknown,
    -- `DataStoreService:GetRequestBudgetForRequestType`, by the name of the request type.
    budget: (requestType: string) -> number,
    -- `task.spawn` and `task.wait`.
    spawn: (fn: () -> ()) -> (),
    wait: (seconds: number) -> (),
    -- `os.clock`.
    clock: () -> number,
    -- Burns the given seconds without yielding, which is all a transform may do to take time.
    spin: (seconds: number) -> (),
    -- `DateTime.now().UnixTimestampMillis`.
    nowMs: () -> number,
    -- `HttpService:JSONEncode`.
    encode: (value: unknown) -> string,
    -- `HttpService:JSONDecode`.
    decode: (text: string) -> unknown,
    -- `EncodingService:CompressBuffer(bytes, Enum.CompressionAlgorithm.Zstd, level)`.
    compressZstd: (bytes: buffer, level: number) -> buffer,
    -- The zstd levels to compare Roblox's frames with.
    zstdLevels: { number },
    -- `TextService:FilterStringAsync` through the port of the player text module
    -- (`createRobloxTextFilter`). A Luau execution task has no player, so every author is absent.
    textFilter: PlayerTextTypes.TextFilter,
    print: (line: string) -> (),
}

export type Options = {
    -- What the store names of this run are derived from.
    runId: string,
    -- The version measurement waits for the next UTC hour when it is at most this far.
    hourWindowSeconds: number,
}

-- An error a data store call raised while a case ran, word for word.
export type SeenError = { op: string, message: string }

export type CaseRecord = {
    kind: "case",
    name: string,
    status: "pass" | "fail" | "skipped",
    -- Why it failed or was skipped.
    message: string?,
    seconds: number,
    errors: { SeenError },
}

export type MeasureRecord = {
    kind: "measure",
    name: string,
    -- The open question of docs/bench.md it speaks to ("Q1" to "Q8"), or "-".
    question: string,
    -- What the fake does today, to read the result against.
    fake: string,
    status: "measured" | "skipped" | "failed",
    -- One sentence saying what the numbers mean, or why there are none.
    reading: string,
    fields: { [string]: unknown },
    seconds: number,
}

-- A measure a case reported while it ran (`Harness.note`), one per line.
export type NoteRecord = { kind: "note", case: string, text: string }

export type DoneRecord = { kind: "done", seconds: number }

export type Record = CaseRecord | MeasureRecord | NoteRecord | DoneRecord

-- Whether a writer outside the server (the runner, through Open Cloud) was seen at work.
export type Outside = { tried: boolean, seen: boolean }

export type MeasureContext = {
    engine: Engine,
    options: Options,
    -- The store of the measurements, and its name for the engine calls that take one.
    store: DataStoreTypes.DataStore,
    storeName: string,
    outside: Outside,
    -- `engine.clock()` when the task started.
    started: number,
}

export type Measured = {
    reading: string,
    fields: { [string]: unknown },
    -- Set when the measurement could not be made: the reading then says why.
    skipped: boolean?,
}

export type Measurement = {
    name: string,
    question: string,
    fake: string,
    -- Why the measurement is never made here; `run` is then absent.
    skip: string?,
    run: ((context: MeasureContext) -> Measured)?,
}

-- What one call drew from the request budgets and how long it took.
export type CallCost = {
    ok: boolean,
    error: string?,
    seconds: number,
    -- Budget before the call minus budget after it, by request type. The budgets refill while the
    -- call runs, so a long call can read lower than it cost.
    spent: { [string]: number },
}

return nil
