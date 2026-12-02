-- Types of the simulated mode that ships to games (requirement A8): synchronous services with a
-- clock the test moves, and failures on demand.
local AuditTypes = require("../modules/audit/AuditTypes")
local ControlTypes = require("../core/control/ControlTypes")
local PlayerDataTypes = require("../PlayerDataTypes")
local ReceiptTypes = require("../modules/receipts/ReceiptTypes")
local ServiceTypes = require("../core/services/ServiceTypes")
local TransactionTypes = require("../modules/transactions/TransactionTypes")

export type FailWhen = "before" | "after"

-- The files of the snapshot test (S8, S9, design 30.8), handed in by the game: the library never
-- touches a file itself, so the testing entry loads nothing of Lune. Paths are `/`-separated and
-- relative to where the game's spec runs; `write` creates the folders it needs.
export type SnapshotFiles = {
    -- nil when the file does not exist.
    read: (path: string) -> string?,
    write: (path: string, contents: string) -> (),
    -- The names of the files of a folder; empty when it does not exist.
    list: (folder: string) -> { string },
}

-- The game's JSON functions (Lune's `serde`). A buffer never reaches them: the snapshot files hold
-- one as `{ "$buffer": "<base64>" }` (`encodeSnapshot`).
export type Json = { encode: (value: unknown) -> string, decode: (text: string) -> unknown }

export type SnapshotOptions = {
    declare: (playerData: PlayerDataTypes.PlayerData) -> (),
    -- "snapshots", at the root of the game's repository.
    folder: string,
    files: SnapshotFiles,
    json: Json,
    -- Live values of the newest shape, by slice key, besides the default and the studio value.
    samples: { [string]: { unknown } }?,
    -- False in CI: a missing file then fails instead of being written.
    writeMissing: boolean,
}

export type CheckMigrationsOptions = {
    declare: (playerData: PlayerDataTypes.PlayerData) -> (),
    folder: string,
    files: SnapshotFiles,
    json: Json,
    -- The options of A21, as the game sets them on its instance: a sample that holds a slice or a
    -- field the build does not declare then fails. A slice's own `unknownFields` is read from its
    -- declaration. "keep" when absent.
    unknownSlices: ControlTypes.UnknownKeys?,
    unknownFields: ControlTypes.UnknownKeys?,
}

-- The numbers of one other slice in a `v<m>.json` file: where it stood when the file was written.
export type OtherNumbers = { version: number, codec: number }

-- A snapshot file once read: `codec<n>.json` has no `version` and no `others`. `stored` holds the
-- stored forms as the file has them, buffers still in their JSON form.
export type SnapshotFile = {
    name: string,
    slice: string,
    codec: number,
    version: number?,
    others: { [string]: OtherNumbers },
    stored: { unknown },
}

-- Files in memory for the specs of the snapshot test (`bench/spec/createMemoryFiles`): the files
-- a game hands in, and the table of their contents by path, which a spec reads and changes.
export type MemoryFiles = {
    files: SnapshotFiles,
    contents: { [string]: string },
}

-- The numbered files of one slice's folder, in ascending order.
export type SliceFiles = { codecs: { number }, versions: { number } }

-- What `interceptCalls` tells a test of one data store call: "before" it reaches the store, or
-- "after" it answered, with the name of the call ("UpdateAsync", "GetAsync") and its key.
export type CallStep = (when: FailWhen, op: string, key: string) -> ()

-- A players port a spec drives (`createPlayersPort`).
export type PlayersStage = {
    port: ServiceTypes.PlayersPort,
    -- Every kick, in order: "<userId> <message>".
    kicks: { string },
    -- Whether a visit of the player is under way.
    present: (userId: number) -> boolean,
    join: (userId: number) -> (),
    leave: (userId: number) -> (),
    -- TeleportInitFailed for a player, with its result ("Failure" when not given).
    failTeleport: (userId: number, result: ServiceTypes.TeleportResult?) -> (),
}

-- The calls of a data store the memory world can fail on demand: a name it does not know would
-- never fail, so the name is checked by the analysis.
export type FailOp =
    "UpdateAsync"
    | "GetAsync"
    | "SetAsync"
    | "RemoveAsync"
    | "ListVersionsAsync"
    | "GetVersionAtTimeAsync"

-- The official modules that own zones of a record (`TestingFormat.MODULE_ZONES`).
export type ModuleName = "receipts" | "inbox" | "orders" | "transactions" | "gifts" | "drops" | "gamePasses"

-- What a seeded story does to the next write of a key: nothing special, or one of the faults above.
export type StoryFault = FailWhen | "none"

-- One simulated experience: data stores every server shares, and one clock.
export type MemoryWorld = {
    -- The services of one more server, with its own job id.
    server: (jobId: string) -> ServiceTypes.Services,
    -- The players of a server, which its services carry as their players port: `join` and `leave`
    -- stand for PlayerAdded and PlayerRemoving, so `bindPlayers` runs as in a live server. One
    -- stage per job id, whatever the number of `server` calls with it. Raises for an unknown id.
    players: (jobId: string) -> PlayersStage,
    -- Moves the clocks forward and runs, in order, everything that became due on the way.
    advance: (seconds: number) -> (),
    -- What a key holds, as a copy; nil when it holds nothing.
    stored: (store: string, key: string) -> unknown,
    -- Writes a key from outside any server, as a tool would.
    put: (store: string, key: string, value: unknown) -> (),
    -- The next call of `op` on `key` fails once: "before" fails it
    -- with nothing written, "after" lets the write land and then fails the call. Asked twice, the
    -- two calls after this one fail, in the order asked.
    failNext: (op: FailOp, key: string, when: FailWhen) -> (),
    -- The server stops where it stands, for good: nothing of it that waits runs again (a crash).
    stop: (jobId: string) -> (),
    -- Everything of the server that waits is held until `thaw`, while the clocks go on. When it
    -- resumes, what is overdue runs at once.
    freeze: (jobId: string) -> (),
    thaw: (jobId: string) -> (),
    -- While set, every call of every server fails with nothing written.
    setOutage: (down: boolean) -> (),
    -- Runs the BindToClose callbacks of one server.
    close: (jobId: string) -> (),
    -- `ServerRestartScheduled` on one server: a restart no earlier than `seconds` from now (E8).
    announceRestart: (jobId: string, seconds: number) -> (),
    -- What the servers reported, in order.
    warnings: { string },
    failures: { string },
    counts: { [string]: number },
    -- The events every server logged (X7), in order.
    logs: { ServiceTypes.LogEvent },
}

-- Clocks, tasks and a report with a manual time, for the specs of the modules (`createManualPorts`).
export type ManualPorts = {
    clocks: {
        clock: () -> number,
        time: () -> number,
    },
    tasks: {
        spawn: (fn: () -> ()) -> (),
        delay: (seconds: number, fn: () -> ()) -> () -> (),
        wait: (seconds: number) -> number,
        resume: (waiter: thread, arrived: boolean) -> (),
    },
    report: {
        warn: (message: string) -> (),
        count: (name: string, amount: number) -> (),
    },
    -- Lets `seconds` pass and runs what was waiting, in the order of the times it waited for.
    advance: (seconds: number) -> (),
    -- Moves one clock alone, as a freeze or a correction of the wall clock does.
    jump: (which: "clock" | "time", seconds: number) -> (),
    now: () -> number,
    warnings: { string },
    counts: { [string]: number },
    errors: { string },
}

-- How the sink answers: at once, after `seconds`, by raising, or never.
export type AuditBenchMode = "ok" | "slow" | "raise" | "hang"

export type AuditBench = {
    ports: ManualPorts,
    audit: AuditTypes.Audit,
    plugin: PlayerDataTypes.Plugin,
    -- The batches the sink received, landed or not, and those it answered for.
    received: { AuditTypes.Batch },
    landed: { AuditTypes.Batch },
    sink: (mode: AuditBenchMode, seconds: number?) -> (),
    -- Applies an operation, as the core's `applied` signal tells it.
    apply: (id: number, coins: number) -> (),
    listening: () -> boolean,
}

-- The data of the test record: coins, and how many times each purchase was granted.
export type ReceiptWallet = { coins: number, grants: { [string]: number } }

export type ReceiptGrantArgs = { purchaseId: string, coins: number }

export type ReceiptBenchServer = {
    job: string,
    playerData: PlayerDataTypes.PlayerData,
    receipts: ReceiptTypes.Receipts,
    plugin: PlayerDataTypes.Plugin,
    -- Adds coins and counts the grant of the purchase. Refuses an amount that is not positive.
    grantCoins: PlayerDataTypes.Operation<ReceiptGrantArgs, number>,
    -- Loads a record, letting time pass until the load answers. True when it is held.
    load: (id: number) -> boolean,
    -- Saves and releases the record this server holds.
    leave: (id: number) -> (),
    -- While true, a write of this server waits after it was asked for, until `resume`.
    hold: (holding: boolean) -> (),
    -- Lets the oldest held write go.
    resume: () -> (),
    wallet: (id: number) -> ReceiptWallet?,
    -- Saves of this server that ended, whatever they answered.
    saves: () -> number,
}

export type ReceiptBench = {
    world: MemoryWorld,
    server: (job: string, config: ReceiptTypes.Config?) -> ReceiptBenchServer,
    -- A server whose product `ReceiptBenchFormat.PRODUCT` grants `ReceiptBenchFormat.COINS` coins.
    sellCoins: (job: string, config: ReceiptTypes.Config?) -> ReceiptBenchServer,
    -- The receipt of a purchase by `ReceiptBenchFormat.USER`, of that product unless told.
    receipt: (purchaseId: string, productId: number?) -> ReceiptTypes.ReceiptInfo,
    -- How many times the key of that player holds the grant of a purchase.
    granted: (purchaseId: string) -> number,
    -- What the key of a player holds: the wallet and the receipts zone, nil when absent.
    stored: (id: number) -> (ReceiptWallet?, unknown),
    -- The key name of a player, for `world.failNext`.
    keyOf: (id: number) -> string,
}

-- The transactions module on one server of a memory world, with the coins game
-- (`createTransactionBench`).
export type TransactionBench = {
    world: MemoryWorld,
    playerData: PlayerDataTypes.PlayerData,
    -- The host the module was given: the one of the core, with what the spec replaced.
    host: PlayerDataTypes.Host,
    transactions: TransactionTypes.Transactions,
    state: TransactionTypes.State,
    decisions: TransactionTypes.DecisionStore,
    -- What the decision store holds, by transaction id, and how many times it was called.
    keys: { [string]: unknown },
    calls: { update: number, remove: number, read: number },
    balance: (id: PlayerDataTypes.Id) -> number?,
    -- The slice of the coins, for a spec that adds a collector, a listener or an operation.
    coins: PlayerDataTypes.Slice<{ balance: number }>,
    -- Loads a record and returns its session; raises when the load is refused.
    load: (id: PlayerDataTypes.Id) -> PlayerDataTypes.Session,
    -- A step that spends coins of a record, and one that earns.
    spend: (id: PlayerDataTypes.Id, amount: number) -> PlayerDataTypes.OperationStep,
    earn: (id: PlayerDataTypes.Id, amount: number) -> PlayerDataTypes.OperationStep,
}

export type NotesSaved = { outcome: PlayerDataTypes.SaveOutcome, mail: unknown, notes: unknown }

export type NotesPlugin = {
    -- Every `afterSave`, in order: the outcome, the zone `mail` the transform saw, and the zone
    -- `notes` of the snapshot the save carried.
    saves: { NotesSaved },
    -- The session ids `ended` was told of, in order.
    ended: { string },
}

-- The slices of `createRecordsGame` (N7): coins in a profile, a build in a slot, a plot score in
-- a member record.
export type RecordsCoins = { balance: number }
export type RecordsBuild = { blocks: number }
export type RecordsPlot = { score: number }

-- A game with several records per player, for the specs of the core (`createRecordsGame`).
export type RecordsGame = {
    playerData: PlayerDataTypes.PlayerData,
    coins: PlayerDataTypes.Slice<RecordsCoins>,
    build: PlayerDataTypes.Slice<RecordsBuild>,
    plot: PlayerDataTypes.Slice<RecordsPlot>,
    -- The id of a slot and of a member record of a player.
    slot: (userId: number, slot: string) -> PlayerDataTypes.Id,
    member: (userId: number, world: string) -> PlayerDataTypes.Id,
    -- Runs a call that may yield in its own thread. Returns the function that gives its result,
    -- nil while it is still running.
    start: <R>(call: () -> R) -> () -> R?,
    -- What the key of a record holds, and one zone of its `meta`, as stored.
    storedKey: (id: PlayerDataTypes.Id) -> unknown,
    storedZone: (id: PlayerDataTypes.Id, zone: string) -> unknown,
}

-- The kinds `createRecordsGame` declares, two slots and fifty member records when not given.
export type RecordsKinds = { slot: { maxSlots: number? }?, member: { maxRecords: number? }? }

return nil
