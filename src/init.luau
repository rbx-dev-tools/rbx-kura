-- Kura: the core, the one entry a game requires, re-exports only. A game builds one instance with
-- `createStore(options)` and declares its slices and operations on it. Each module (receipts, the
-- inbox, trades...) is a package of its own the game installs only if it wants it, and turns on
-- with its `create` function, given that instance (docs/installation.md):
--
--   local Kura = require(ServerStorage.Packages.Kura)
--   local Receipts = require(ServerStorage.Packages.Receipts)
--   local store = Kura.createStore({ storeName = "mygame" })
--   local receipts = Receipts.create(store)
--
-- This entry loads no module. A module reaches the core through this entry alone: the store and
-- `internal`, the parts of the core a module builds on, its host among them (design 11.1). On Roblox the
-- library finds the engine itself; a spec passes `services` in the options. What a game's specs
-- use (the memory world with failure injection, the check of the declarations) is the entry
-- `testing/`, which `loadTesting()` loads on demand and this file never does at load time.
local ControlTypes = require("@self/core/control/ControlTypes")
local KuraTypes = require("@self/KuraTypes")
local LibraryTypes = require("@self/libraries/LibraryTypes")
local NamingTypes = require("@self/core/naming/NamingTypes")
local RecordTypes = require("@self/core/record/RecordTypes")
local ServiceTypes = require("@self/core/services/ServiceTypes")
local TestingTypes = require("@self/testing/TestingTypes")
local bindPlayersAsync = require("@self/core/store/bindPlayers")
local buildName = require("@self/core/naming/buildName")
local callGame = require("@self/libraries/callGame")
local containsBuffer = require("@self/libraries/containsBuffer")
local createRobloxServices = require("@self/core/services/createRobloxServices")
local createStore = require("@self/core/store/createStore")
local erasurePatterns = require("@self/core/naming/erasurePatterns")
local generateErasureTemplates = require("@self/core/naming/generateErasureTemplates")
local idOf = require("@self/core/naming/idOf")
local loadTesting = require("@self/core/store/loadTesting")
local parseName = require("@self/core/naming/parseName")
local perItem = require("@self/core/slices/perItem")
local pluginSurface = require("@self/core/plugin/pluginSurface")
local readPagesAsync = require("@self/libraries/readPages")
local serializers = require("@self/serializers/serializers")
local subjectOf = require("@self/core/naming/subjectOf")

export type Store = KuraTypes.Store
export type Config = KuraTypes.Config
export type Id = KuraTypes.Id
export type Cleanup = KuraTypes.Cleanup
export type Result<R> = KuraTypes.Result<R>
export type ResultOf<R, E> = KuraTypes.ResultOf<R, E>
export type ApplyResult<R, T> = KuraTypes.ApplyResult<R, T>
export type StepsResult = KuraTypes.StepsResult
export type StepRefusal = KuraTypes.StepRefusal
export type StepCause = KuraTypes.StepCause
export type PlayerHandle = KuraTypes.PlayerHandle
export type Reason = KuraTypes.Reason
export type AllowReason = KuraTypes.AllowReason
export type BlockReason = KuraTypes.BlockReason
export type UpdateReason = KuraTypes.UpdateReason
export type ApplyReason = KuraTypes.ApplyReason
export type StepsReason = KuraTypes.StepsReason
export type AcquireReason = KuraTypes.AcquireReason
export type LoadReason = KuraTypes.LoadReason
export type WaitReason = KuraTypes.WaitReason
export type ViewReason = KuraTypes.ViewReason
export type CreateRecordReason = KuraTypes.CreateRecordReason
export type DeleteRecordReason = KuraTypes.DeleteRecordReason
export type ResetReason = KuraTypes.ResetReason
export type EraseReason = KuraTypes.EraseReason
export type QuarantineReason = KuraTypes.QuarantineReason
export type RepairReason = KuraTypes.RepairReason
export type ExportReason = KuraTypes.ExportReason
export type VersionsReason = KuraTypes.VersionsReason
export type RestoreReason = KuraTypes.RestoreReason
export type Failure = KuraTypes.Failure
export type SaveOutcome = KuraTypes.SaveOutcome
export type Health = KuraTypes.Health
export type SaveInfo = KuraTypes.SaveInfo
export type TeleportRefusal = KuraTypes.TeleportRefusal
export type Slice<T> = KuraTypes.Slice<T>
export type SliceDefinition<T> = KuraTypes.SliceDefinition<T>
-- any: an `Operation<A, R>` named without its slice's data takes every operation (design 31.1).
export type Operation<A, R, T = any> = KuraTypes.Operation<A, R, T>
export type OperationDefinition<T, A, R> = KuraTypes.OperationDefinition<T, A, R>
export type Migration = KuraTypes.Migration
export type Serializer<T> = KuraTypes.Serializer<T>
export type AnySerializer = KuraTypes.AnySerializer
export type Step = KuraTypes.Step
export type OperationStep = KuraTypes.OperationStep
export type UpdateStep = KuraTypes.UpdateStep
export type Session = KuraTypes.Session
export type RecordState = KuraTypes.RecordState
export type LoadPhase = KuraTypes.LoadPhase
export type EndReason = KuraTypes.EndReason
export type GameReleaseReason = KuraTypes.GameReleaseReason
export type View = KuraTypes.View
export type RecordInfo = KuraTypes.RecordInfo
export type RecordHolder = KuraTypes.RecordHolder
export type StorageState = ServiceTypes.StorageState
export type StorageOption = ControlTypes.StorageOption
export type Applied = KuraTypes.Applied
export type QuarantineCopy = KuraTypes.QuarantineCopy
export type Request = KuraTypes.Request
export type AllowHook = KuraTypes.AllowHook
export type Pending<R> = KuraTypes.Pending<R>
export type PendingStatus = KuraTypes.PendingStatus
-- What a module is built on (design 11.1).
export type Plugin = KuraTypes.Plugin
export type Host = KuraTypes.Host
export type SaveContext = KuraTypes.SaveContext
export type Moved = KuraTypes.Moved
export type Services = ServiceTypes.Services
-- The ports `Services` is made of (design 3), for a game that writes its own stores or services
-- for its tests: nothing needs to require a file under `core/`.
export type DataStores = ServiceTypes.DataStores
export type DataStore = ServiceTypes.DataStore
export type Transform = ServiceTypes.Transform
export type KeyInfo = ServiceTypes.KeyInfo
export type VersionInfo = ServiceTypes.VersionInfo
export type Tasks = ServiceTypes.Tasks
export type Server = ServiceTypes.Server
export type PlayersPort = ServiceTypes.PlayersPort
export type TeleportResult = ServiceTypes.TeleportResult
export type BudgetPort = ServiceTypes.BudgetPort
export type RequestType = ServiceTypes.RequestType
export type Json = ServiceTypes.Json
export type LogEvent = ServiceTypes.LogEvent
export type LogLevel = ServiceTypes.LogLevel
export type LogStep = ServiceTypes.LogStep
export type RobloxEngine = ServiceTypes.RobloxEngine
export type RobloxOptions = ServiceTypes.RobloxOptions
export type LoadMode = KuraTypes.LoadMode
export type Name = NamingTypes.Name
export type Subject = KuraTypes.Subject
export type RecordKind = KuraTypes.RecordKind
export type ListedRecord = KuraTypes.ListedRecord
export type PlayerExport = KuraTypes.PlayerExport
export type ExportedRecord = KuraTypes.ExportedRecord
export type ExportStatus = KuraTypes.ExportStatus
export type RecordVersion = KuraTypes.RecordVersion
export type RestoreOptions = KuraTypes.RestoreOptions
export type Member = KuraTypes.Member
export type ErasureTemplates = NamingTypes.ErasureTemplates
export type StoreNames = NamingTypes.StoreNames
-- What a module builds on beyond the types above (design 11.1): a module is a package of its own
-- that names the core's types through this entry, as a third-party plug-in would.
export type NamedStep = KuraTypes.NamedStep
export type StepsMode = KuraTypes.StepsMode
export type Tried = KuraTypes.Tried
export type PendingControl<R> = KuraTypes.PendingControl<R>
export type Signal<T...> = LibraryTypes.Signal<T...>
export type Gate<T> = LibraryTypes.Gate<T>
export type Resume = LibraryTypes.Resume
export type Stamp = LibraryTypes.Stamp
-- A record as stored (design 5), what `internal.readRecord` answers and `internal.writeRecord` takes.
export type StoredRecord = RecordTypes.Record
export type RecordProblem = RecordTypes.Problem
export type RecordWritten = RecordTypes.Written
-- What the entry `testing/` takes and answers (`loadTesting()`), named here since a function call
-- names no type: its types file is the one file of `testing/` this entry requires, and it loads nothing.
export type MemoryWorld = TestingTypes.MemoryWorld
export type PlayersStage = TestingTypes.PlayersStage
export type FailWhen = TestingTypes.FailWhen
export type FailOp = TestingTypes.FailOp
export type SnapshotFiles = TestingTypes.SnapshotFiles
export type SnapshotJson = TestingTypes.Json
export type SnapshotOptions = TestingTypes.SnapshotOptions
export type CheckMigrationsOptions = TestingTypes.CheckMigrationsOptions

return {
    -- The core.
    createStore = createStore,
    -- The services over the engine with the game's own sinks, for `services` in the options:
    -- `createRobloxServices({ count = ..., fail = ..., log = ... })`.
    createRobloxServices = createRobloxServices,
    bindPlayersAsync = bindPlayersAsync,
    buildName = buildName,
    parseName = parseName,
    -- The key patterns to declare for Roblox's automatic erasure, from the store names used (N6).
    erasurePatterns = erasurePatterns,
    -- Every template to declare for Roblox's automatic erasure: the key templates of the profiles
    -- and one data store template per store of players, for their slots and member records (N6, N7).
    generateErasureTemplates = generateErasureTemplates,
    -- Between a subject (a profile, a world, a slot, a member record) and the id the calls take (N7).
    idOf = idOf,
    subjectOf = subjectOf,
    -- An amount summed over the items of a list, cached per frozen item (A10, design 19.3, 35.7).
    perItem = perItem,
    -- Serializers of Roblox datatypes and their combinators, for the `serializer` of a slice (S4).
    serializers = serializers,
    -- Runs a function that must not yield (A12): `callGame(true, fn, ...)` answers the failure
    -- (a raise or a yield, with its stack) first, as the library does for every function of the
    -- game it calls.
    callGame = callGame,
    -- Every page of a data store listing, with a retry per page (ListKeysAsync, ListVersionsAsync).
    readPagesAsync = readPagesAsync,
    -- Whether a value holds a buffer anywhere, for a slice whose `validate` refuses buffers.
    containsBuffer = containsBuffer,
    -- For the modules of this repository, outside the 1.0 promise (design 11.1): the host of a
    -- store, the stored record and the generic helpers of the core. A game never needs it.
    internal = pluginSurface,
    -- The entry `testing/` for a game's Lune specs, loaded on demand (A8, A15).
    loadTesting = loadTesting,
}
