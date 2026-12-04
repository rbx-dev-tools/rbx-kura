-- What a module builds on beyond the store (design 11.1), reachable on purpose as
-- `Kura.internal`: each official module is a package of its own that reaches the core only through
-- the entry, as a third-party plug-in would, and these are the parts of the core it needs. A game
-- never needs them. They are outside the 1.0 promise.
local RecordFormat = require("../record/RecordFormat")
local ViewFormat = require("../view/ViewFormat")
local asTable = require("../../libraries/asTable")
local buildName = require("../naming/buildName")
local callGame = require("../../libraries/callGame")
local carryData = require("../../libraries/carryData")
local carryKeyInfo = require("../record/carryKeyInfo")
local carryTypes = require("../../libraries/carryTypes")
local copyLists = require("../../libraries/copyLists")
local createGate = require("../../libraries/createGate")
local createPending = require("../../libraries/createPending")
local createSignal = require("../../libraries/createSignal")
local deepCopy = require("../../libraries/deepCopy")
local deepFreeze = require("../../libraries/deepFreeze")
local estimateBytes = require("../../libraries/estimateBytes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local failureVerb = require("../../libraries/failureVerb")
local fillFromDefault = require("../slices/fillFromDefault")
local foldClock = require("../record/foldClock")
local hostOf = require("../store/hostOf")
local inferValidator = require("../slices/inferValidator")
local isStorable = require("../../libraries/isStorable")
local keepNewest = require("../../libraries/keepNewest")
local measureBytes = require("../../libraries/measureBytes")
local mergeLists = require("../../libraries/mergeLists")
local nextBackoff = require("../../libraries/nextBackoff")
local parseName = require("../naming/parseName")
local readNumbers = require("../../libraries/readNumbers")
local readPagesAsync = require("../../libraries/readPages")
local readRecord = require("../record/readRecord")
local refusedPending = require("../../libraries/refusedPending")
local safeCall = require("../../libraries/safeCall")
local safeRun = require("../../libraries/safeRun")
local sortedKeys = require("../../libraries/sortedKeys")
local stampWritten = require("../record/stampWritten")
local storableBytes = require("../../libraries/storableBytes")
local writeRecord = require("../record/writeRecord")

return table.freeze({
    -- The host of a store: what a module registers on and reaches the core through.
    hostOf = hostOf,
    -- The stored record of another server's player, for a module that writes it outside any
    -- session (the inbox deposit, a support order: design 6.3, 33.1). `readRecord` reads and
    -- checks a stored value, `writeRecord` builds one, `stampWritten` stamps a write, `foldClock`
    -- folds the stamp of the owner's last write first (A20), `carryKeyInfo` keeps the key's user
    -- ids and metadata through a transform. `RECORD_FORMAT` is the format a new record is written in.
    readRecord = readRecord,
    writeRecord = writeRecord,
    stampWritten = stampWritten,
    foldClock = foldClock,
    carryKeyInfo = carryKeyInfo,
    RECORD_FORMAT = RecordFormat.FORMAT,
    -- How a slice turns its default into a value and a validator (the shared mode, design 34).
    fillFromDefault = fillFromDefault,
    inferValidator = inferValidator,
    -- What the core keeps of the request budget before a background write gives way.
    BUDGET_FLOOR = ViewFormat.BUDGET_FLOOR,
    -- The one place an id becomes a store name and a key (`buildName`), and back (`parseName`):
    -- a game uses `store.nameOf(id)`.
    buildName = buildName,
    parseName = parseName,
    -- Runs a function of the game that must not yield (A12): `callGame(true, fn, ...)` answers the
    -- failure (a raise or a yield, with its stack) first, as the core does for every function of
    -- the game it calls.
    callGame = callGame,
    -- Every page of a data store listing, with a retry per page (ListKeysAsync, ListVersionsAsync).
    readPagesAsync = readPagesAsync,
    -- Generic helpers of the core, so a module does not carry copies of its own.
    asTable = asTable,
    carryData = carryData,
    carryTypes = carryTypes,
    copyLists = copyLists,
    createGate = createGate,
    createPending = createPending,
    createSignal = createSignal,
    deepCopy = deepCopy,
    deepFreeze = deepFreeze,
    estimateBytes = estimateBytes,
    exhaustiveMatch = exhaustiveMatch,
    failureVerb = failureVerb,
    isStorable = isStorable,
    keepNewest = keepNewest,
    measureBytes = measureBytes,
    mergeLists = mergeLists,
    nextBackoff = nextBackoff,
    readNumbers = readNumbers,
    refusedPending = refusedPending,
    safeCall = safeCall,
    safeRun = safeRun,
    sortedKeys = sortedKeys,
    storableBytes = storableBytes,
})
