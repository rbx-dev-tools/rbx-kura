-- Every option a game can set, declared once with its scopes, its default and what Studio and the
-- tests do with it (design 18.1, requirements C1, C2, C4). `resolveOptions` is the only reader.
-- The table of tunables in `docs/requirements.md` is the documentation of this file: `ROWS` says
-- where each of its rows lives, and a spec compares the two.
local BudgetFormat = require("../budget/BudgetFormat")
local ControlTypes = require("./ControlTypes")
local SessionFormat = require("../session/SessionFormat")
local SliceFormat = require("../slices/SliceFormat")
local ViewFormat = require("../view/ViewFormat")

local OPTIONS: { [string]: ControlTypes.Option } = {
    -- The rules of the kind of record this instance holds (C3).
    mode = { scopes = { "instance" }, kind = "mode", default = "session", development = "asSet" },
    -- A fresh read before every write that may commit (design 6.5).
    freshReadBeforeWrite = {
        scopes = { "instance" },
        kind = "boolean",
        default = SessionFormat.FRESH_READ_BEFORE_WRITE,
        development = "asSet",
    },
    -- Every value handed out is deep-frozen (A10). On everywhere by default: it costs under 2% of the
    -- check every edit already pays (docs/values.md), and a change in place would otherwise escape
    -- the totals of A3. A slice may turn it off in production only.
    freezeValues = { scopes = { "instance", "slice" }, kind = "boolean", default = true, development = "forced" },
    -- What `run` and `edit` get (A10, design 19.2): a private deep copy, or the frozen value itself.
    writes = { scopes = { "instance", "slice", "operation" }, kind = "writes", default = "copy", development = "asSet" },
    -- Each operation and edit runs twice on the same input, and the two must agree (A11, design 20.1).
    doubleRun = { scopes = { "instance", "slice" }, kind = "boolean", default = false, development = "forced" },
    -- Each save replays what was applied since the last one and compares (A11, design 20.2).
    replayCheck = { scopes = { "instance", "slice" }, kind = "boolean", default = false, development = "forced" },
    -- Game code runs in a coroutine made for the call, so a yield is found (A12, design 20.3).
    detectYields = { scopes = { "instance" }, kind = "boolean", default = true, development = "forced" },
    -- Each new value of a slice is checked whole on its stored form, with its depth and the path of
    -- what is wrong, instead of on its new tables only (I6, design 20.4).
    validateEveryWrite = {
        scopes = { "instance", "slice" },
        kind = "boolean",
        default = false,
        development = "forced",
    },
    -- A plain update that lowers a declared total raises, instead of being applied and counted (A3).
    strictUpdates = { scopes = { "instance" }, kind = "boolean", default = false, development = "forced" },
    -- The largest encoded size of a slice, in bytes (E7).
    maxBytes = {
        scopes = { "instance", "slice" },
        kind = "number",
        default = SliceFormat.SLICE_MAX_BYTES,
        development = "asSet",
    },
    -- Refuses a buffer in the stored value of a slice (docs/values.md): for a slice whose stored
    -- JSON must stay readable by tools that do not decode buffers.
    refuseBuffers = { scopes = { "instance", "slice" }, kind = "boolean", default = false, development = "asSet" },
    -- How new serializer entries and migration steps reach the stored data (S3, design 30.5).
    rollout = { scopes = { "instance" }, kind = "rollout", default = "atOnce", development = "asSet" },
    -- The share of the request budgets left to the game's own requests (E3, design 23.4): the
    -- library keeps its writes within the rest, and stretches its renewals when that is short.
    budgetReserve = {
        scopes = { "instance" },
        kind = "share",
        default = BudgetFormat.RESERVE,
        development = "asSet",
    },
    -- The renewal period, in seconds (E3, E10): the periodic save, the most a crash loses; the
    -- lease, the stretch of a save waiting for the budget and the load timeout follow from it
    -- (`sessionTimes`). Refused outside the range the bench proved.
    renewSeconds = {
        scopes = { "instance" },
        kind = "period",
        default = SessionFormat.RENEW_PERIOD_SECONDS,
        development = "asSet",
    },
    -- The events of every protocol step, at the level `debug` (X7). Also switched live.
    debug = { scopes = { "instance" }, kind = "boolean", default = false, development = "asSet" },
    -- How long a view is answered from the memory of this server, in seconds (A17, design 29.1).
    viewSeconds = { scopes = { "instance" }, kind = "number", default = ViewFormat.SECONDS, development = "asSet" },
    -- How many records the views of this server keep at most (A17).
    viewEntries = { scopes = { "instance" }, kind = "number", default = ViewFormat.ENTRIES, development = "asSet" },
    -- How many reads the views of this server send in a minute at most (A17).
    viewReadsPerMinute = {
        scopes = { "instance" },
        kind = "number",
        default = ViewFormat.READS_PER_MINUTE,
        development = "asSet",
    },
    -- Where the records live (A18, design 29.2, 35.3): Roblox's data stores, memory stores when Studio
    -- has no access to them, or the real records never written (`readOnly`). Taken as set in Studio;
    -- a live server never serves memory nor readOnly.
    storage = {
        scopes = { "instance" },
        kind = "storage",
        default = "auto",
        development = "asSet",
    },
    -- A player who joins starts from the defaults of every slice, kept across teleports (A34,
    -- design 35.4). The game sets it where it wants it, a test place.
    freshOnJoin = { scopes = { "instance" }, kind = "boolean", default = false, development = "asSet" },
    -- A load refuses a record that holds a slice its build does not declare (A21, design 29.6).
    unknownSlices = { scopes = { "instance" }, kind = "unknownKeys", default = "keep", development = "asSet" },
}
for _, option in OPTIONS do
    table.freeze(option.scopes)
    table.freeze(option)
end
table.freeze(OPTIONS)

-- The fields of a declaration that are not options: what it declares. A name that is neither a
-- field of its scope nor an option of that scope is refused (C2).
local FIELDS: { [ControlTypes.Scope]: { [string]: boolean } } = {
    instance = {
        storeName = true,
        storeNames = true,
        testers = true,
        acknowledgedReset = true,
        kinds = true,
        services = true,
    },
    slice = {
        key = true,
        default = true,
        studio = true,
        validate = true,
        migrations = true,
        serializer = true,
        kind = true,
        valuables = true,
        reconcile = true,
    },
    operation = { name = true, run = true, category = true, once = true, marker = true },
}
for _, fields in FIELDS do
    table.freeze(fields)
end
table.freeze(FIELDS)

-- Each row of the table of tunables in the requirements, in its order, and where it lives.
local ROWS: { ControlTypes.Row } = {
    { row = "Mode of a kind of record (C3)", kind = "options", options = { "mode" } },
    { row = "Freeze of values handed out (A10)", kind = "options", options = { "freezeValues" } },
    { row = "Writing mode, `writes` (A10)", kind = "options", options = { "writes" } },
    { row = "Serializer of a slice (A2, S4)", kind = "elsewhere", where = "the `serializer` field of a slice" },
    {
        row = "Compact stored form",
        kind = "elsewhere",
        where = "the serializer `serializers.compact` given as the `serializer` field of a slice",
    },
    { row = "Buffers in a slice, refused with `refuseBuffers`", kind = "options", options = { "refuseBuffers" } },
    {
        row = "Deep fill from the default, `reconcile` (A2)",
        kind = "elsewhere",
        where = "the `reconcile` field of a slice",
    },
    {
        row = "Store and key naming (N3)",
        kind = "elsewhere",
        where = "the field `storeName` of the instance, used as is",
    },
    {
        row = "Renewal period, `renewSeconds`, and the lease, the wait of a save for the budget and the load timeout that follow from it (P2 to P4, E3, E10)",
        kind = "options",
        options = { "renewSeconds" },
    },
    { row = "Margins, wait on join (P2 to P4)", kind = "elsewhere", where = "SessionFormat" },
    {
        row = "Retries and back-off after a throttle code (E3)",
        kind = "elsewhere",
        where = "SessionFormat and BudgetFormat",
    },
    {
        row = "Share of the request budget left to the game, `budgetReserve` (E3)",
        kind = "options",
        options = { "budgetReserve" },
    },
    { row = "Fresh read before a write that may commit (P7)", kind = "options", options = { "freshReadBeforeWrite" } },
    { row = "Size limit, `maxBytes` (E7)", kind = "options", options = { "maxBytes" } },
    {
        row = "Modules (receipts, inbox, orders, transactions, audit, switches)",
        kind = "elsewhere",
        where = "a `create<Module>(store)` call per module",
    },
    {
        row = "Bounds of the orders, `maxPending`, `maxPerSender`, `maxBytes` (T3, X4)",
        kind = "elsewhere",
        where = "the config of `createOrders(store, config)`",
    },
    {
        row = "Partners an inbox remembers, `sentKept`, `appliedMaxPartners`, `appliedKeepSeconds` (T3)",
        kind = "elsewhere",
        where = "the config of `createInbox(store, config)`",
    },
    {
        row = "Credits parked, `parkedMaxEntries` (T3)",
        kind = "elsewhere",
        where = "the config of `createInbox(store, config)`",
    },
    {
        row = "Markers of a record, `MAX_MARKERS`, and items on the ground, `maxItems` (A16, T1)",
        kind = "elsewhere",
        where = "a constant of the core for markers, the config of `createDrops(store, config)` for items",
    },
    {
        row = "Storage port (the injected services, A8)",
        kind = "elsewhere",
        where = "the services given to `createStore`",
    },
    { row = "Replay check, double run (A11)", kind = "options", options = { "replayCheck", "doubleRun" } },
    { row = "Yield detection (A12)", kind = "options", options = { "detectYields" } },
    {
        row = "Refusal of a plain update that lowers a total (A3)",
        kind = "options",
        options = { "strictUpdates" },
    },
    {
        row = "Validation of the stored form at every write (I6)",
        kind = "options",
        options = { "validateEveryWrite" },
    },
    { row = "Debug events of the log (X7)", kind = "options", options = { "debug" } },
    { row = "How long a view is kept, `viewSeconds` (A17)", kind = "options", options = { "viewSeconds" } },
    { row = "How many records the views keep, `viewEntries` (A17)", kind = "options", options = { "viewEntries" } },
    {
        row = "Reads of the views per minute, `viewReadsPerMinute` (A17)",
        kind = "options",
        options = { "viewReadsPerMinute" },
    },
    {
        row = "Kinds of records and their bounds, `kinds` (N7, N8)",
        kind = "elsewhere",
        where = "the field `kinds` of the instance, and `kind` of a slice",
    },
    { row = "Storage in Studio, `storage` (A18)", kind = "options", options = { "storage" } },
    {
        row = "How new serializer entries and migration steps reach the stored data, `rollout` (S3, version 9)",
        kind = "options",
        options = { "rollout" },
    },
    { row = "Unknown slices at load, `unknownSlices` (A21)", kind = "options", options = { "unknownSlices" } },
    { row = "Fresh start of a player who joins, `freshOnJoin` (A34)", kind = "options", options = { "freshOnJoin" } },
}
table.freeze(ROWS)

-- Scopes the requirements give an option that this build does not take yet, with the item of
-- design section 27 that adds them.
local SCOPES_LATER: { [string]: { scope: ControlTypes.Scope, item: string } } = {}
table.freeze(SCOPES_LATER)

-- What a development environment forces a forced check to.
local FORCED_VALUE = true

-- Above this time, a copy-mode operation or edit warns in Studio, once per slice, that the slice
-- would rather be written in clone mode (design 19.2): about 1 ms, where a deep copy starts to
-- cost more than the frame can spare (docs/immutability.md: under 60 us on ordinary slices, 4.5 to
-- 6.4 ms on an inventory of 2,000 items).
local COPY_WARN_SECONDS = 0.001

-- Above this many writes kept in one record within `FAST_WRITES_SECONDS`, Studio warns once per
-- record (requirement A5): a value that changes every frame belongs outside the record, or in one
-- `applyAll`, not in a write per change. A write of several slices counts once per slice.
local FAST_WRITES = 10
local FAST_WRITES_SECONDS = 1

-- The most entries the replay log of a session keeps between two confirmed saves (design 20.2).
-- Past it the replay of that save is skipped, with a warning.
local REPLAY_MAX_ENTRIES = 512

return table.freeze({
    OPTIONS = OPTIONS,
    FIELDS = FIELDS,
    ROWS = ROWS,
    SCOPES_LATER = SCOPES_LATER,
    FORCED_VALUE = FORCED_VALUE,
    COPY_WARN_SECONDS = COPY_WARN_SECONDS,
    FAST_WRITES = FAST_WRITES,
    FAST_WRITES_SECONDS = FAST_WRITES_SECONDS,
    REPLAY_MAX_ENTRIES = REPLAY_MAX_ENTRIES,
})
