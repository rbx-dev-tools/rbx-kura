-- rbx-playerdata: the one entry a game requires, re-exports only. A game builds one instance with
-- `createPlayerData(options)`, declares its slices and operations on it, and turns on the modules
-- it needs with their `create<Module>` function, each given that instance. On Roblox the library
-- finds the engine itself; a spec passes `services` in the options:
--
--   local PlayerData = require(ServerStorage.PlayerData)
--   local playerData = PlayerData.createPlayerData({ game = "mygame", dataVersion = 1 })
--   local receipts = PlayerData.createReceipts(playerData)
--
-- A module a game never creates costs nothing: it registers no plug-in and its zone never appears
-- in a record. What a game's specs use (the memory world with failure injection, the check of
-- the declarations) is the entry `testing/` (`init.luau` there), which this file does not load.
local AuditTypes = require("@self/modules/audit/AuditTypes")
local ControlTypes = require("@self/core/control/ControlTypes")
local DropTypes = require("@self/modules/drops/DropTypes")
local GamePassTypes = require("@self/modules/gamePasses/GamePassTypes")
local GiftTypes = require("@self/modules/gifts/GiftTypes")
local InboxTypes = require("@self/modules/inbox/InboxTypes")
local NamingTypes = require("@self/core/naming/NamingTypes")
local OrdersTypes = require("@self/modules/orders/OrdersTypes")
local PlayerDataTypes = require("@self/PlayerDataTypes")
local PlayerTextTypes = require("@self/modules/playerText/PlayerTextTypes")
local ReceiptTypes = require("@self/modules/receipts/ReceiptTypes")
local ServiceTypes = require("@self/core/services/ServiceTypes")
local SharedTypes = require("@self/modules/shared/SharedTypes")
local SwitchTypes = require("@self/modules/switches/SwitchTypes")
local TransactionTypes = require("@self/modules/transactions/TransactionTypes")
local bindPlayers = require("@self/core/store/bindPlayers")
local buildName = require("@self/core/naming/buildName")
local callGame = require("@self/libraries/callGame")
local codecs = require("@self/modules/codecs/codecs")
local createAnalyticsSink = require("@self/modules/audit/createAnalyticsSink")
local createAudit = require("@self/modules/audit/createAudit")
local createDrops = require("@self/modules/drops/createDrops")
local createGamePasses = require("@self/modules/gamePasses/createGamePasses")
local createGifts = require("@self/modules/gifts/createGifts")
local createInbox = require("@self/modules/inbox/createInbox")
local createOrders = require("@self/modules/orders/createOrders")
local createPlayerData = require("@self/core/store/createPlayerData")
local createPlayerText = require("@self/modules/playerText/createPlayerText")
local createReceipts = require("@self/modules/receipts/createReceipts")
local createRobloxServices = require("@self/core/services/createRobloxServices")
local createRobloxTextFilter = require("@self/modules/playerText/createRobloxTextFilter")
local createShared = require("@self/modules/shared/createShared")
local createSwitches = require("@self/modules/switches/createSwitches")
local createTransactions = require("@self/modules/transactions/createTransactions")
local erasurePatterns = require("@self/core/naming/erasurePatterns")
local exhaustiveMatch = require("@self/libraries/exhaustiveMatch")
local generateErasureTemplates = require("@self/core/naming/generateErasureTemplates")
local idOf = require("@self/core/naming/idOf")
local mapEconomyEvents = require("@self/modules/audit/mapEconomyEvents")
local noYield = require("@self/libraries/noYield")
local parseName = require("@self/core/naming/parseName")
local perItem = require("@self/core/slices/perItem")
local readPages = require("@self/libraries/readPages")
local reconcileRecords = require("@self/core/records/reconcileRecords")
local subjectOf = require("@self/core/naming/subjectOf")
local sweepOutbox = require("@self/modules/inbox/sweepOutbox")
local sweepTransactions = require("@self/modules/transactions/sweepTransactions")

export type PlayerData = PlayerDataTypes.PlayerData
export type Config = PlayerDataTypes.Config
export type Id = PlayerDataTypes.Id
export type Cleanup = PlayerDataTypes.Cleanup
export type Result<R> = PlayerDataTypes.Result<R>
export type ApplyResult<R, T> = PlayerDataTypes.ApplyResult<R, T>
export type StepsResult = PlayerDataTypes.StepsResult
export type StepRefusal = PlayerDataTypes.StepRefusal
export type StepCause = PlayerDataTypes.StepCause
export type PlayerHandle = PlayerDataTypes.PlayerHandle
export type Reason = PlayerDataTypes.Reason
export type Failure = PlayerDataTypes.Failure
export type SaveOutcome = PlayerDataTypes.SaveOutcome
export type Health = PlayerDataTypes.Health
export type SaveInfo = PlayerDataTypes.SaveInfo
export type TeleportRefusal = PlayerDataTypes.TeleportRefusal
export type Slice<T> = PlayerDataTypes.Slice<T>
export type SliceDefinition<T> = PlayerDataTypes.SliceDefinition<T>
-- any: an `Operation<A, R>` named without its slice's data takes every operation (design 31.1).
export type Operation<A, R, T = any> = PlayerDataTypes.Operation<A, R, T>
export type OperationDefinition<T, A, R> = PlayerDataTypes.OperationDefinition<T, A, R>
export type Migration = PlayerDataTypes.Migration
export type Codec<T> = PlayerDataTypes.Codec<T>
export type AnyCodec = PlayerDataTypes.AnyCodec
export type Step = PlayerDataTypes.Step
export type OperationStep = PlayerDataTypes.OperationStep
export type UpdateStep = PlayerDataTypes.UpdateStep
export type Session = PlayerDataTypes.Session
export type RecordState = PlayerDataTypes.RecordState
export type LoadPhase = PlayerDataTypes.LoadPhase
export type EndReason = PlayerDataTypes.EndReason
export type GameReleaseReason = PlayerDataTypes.GameReleaseReason
export type View = PlayerDataTypes.View
export type RecordInfo = PlayerDataTypes.RecordInfo
export type RecordHolder = PlayerDataTypes.RecordHolder
export type StorageState = ServiceTypes.StorageState
export type StorageOption = ControlTypes.StorageOption
export type Applied = PlayerDataTypes.Applied
export type QuarantineCopy = PlayerDataTypes.QuarantineCopy
export type Request = PlayerDataTypes.Request
export type AllowHook = PlayerDataTypes.AllowHook
export type Pending<R> = PlayerDataTypes.Pending<R>
export type PendingStatus = PlayerDataTypes.PendingStatus
-- What a module is built on (design 11.1).
export type Plugin = PlayerDataTypes.Plugin
export type Host = PlayerDataTypes.Host
export type SaveContext = PlayerDataTypes.SaveContext
export type Moved = PlayerDataTypes.Moved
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
export type LoadMode = PlayerDataTypes.LoadMode
export type Name = NamingTypes.Name
export type Subject = PlayerDataTypes.Subject
export type RecordKind = PlayerDataTypes.RecordKind
export type ListedRecord = PlayerDataTypes.ListedRecord
export type PlayerExport = PlayerDataTypes.PlayerExport
export type ExportedRecord = PlayerDataTypes.ExportedRecord
export type ExportStatus = PlayerDataTypes.ExportStatus
export type RecordVersion = PlayerDataTypes.RecordVersion
export type RestoreOptions = PlayerDataTypes.RestoreOptions
export type Member = PlayerDataTypes.Member
export type ErasureTemplates = NamingTypes.ErasureTemplates
-- The modules: what each `create<Module>` returns, and what the game hands to it or gets from it.
export type Receipts = ReceiptTypes.Receipts
export type ReceiptInfo = ReceiptTypes.ReceiptInfo
export type ReceiptAnswer = ReceiptTypes.Answer
export type ReceiptDecision = ReceiptTypes.Decision
export type GamePasses = GamePassTypes.GamePasses
export type PassOwnership = GamePassTypes.Ownership
export type PassStatus = GamePassTypes.Status
export type Inbox = InboxTypes.Inbox
export type Transfer = InboxTypes.Transfer
export type Delivery = InboxTypes.Delivery
export type Orders = OrdersTypes.Orders
export type OrderRequest = OrdersTypes.OrderRequest
export type SupportOrder = OrdersTypes.SupportOrder
export type OrdersView = OrdersTypes.OrdersView
export type Refund = OrdersTypes.Refund
export type Gifts = GiftTypes.Gifts
export type Transactions = TransactionTypes.Transactions
export type Switches = SwitchTypes.Switches
export type Drops = DropTypes.Drops
export type PlayerText = PlayerTextTypes.PlayerText
export type TextEntry = PlayerTextTypes.Entry
export type Audit = AuditTypes.Audit
-- Data several servers write at once (P6, design 34): a guild, a counter.
export type Shared<T> = SharedTypes.Shared<T>
export type SharedDefinition<T> = SharedTypes.Definition<T>
export type SharedOperation<A, R, T> = SharedTypes.Operation<A, R, T>
export type SharedOperationDefinition<T, A, R> = SharedTypes.OperationDefinition<T, A, R>
export type AuditSink = AuditTypes.Sink
-- What the tools of the package take and answer (`sweepOutbox`, `sweepTransactions`).
export type InboxLimits = InboxTypes.Limits
export type Swept = InboxTypes.Swept
export type SweepPorts = TransactionTypes.SweepPorts
export type SweepReport = TransactionTypes.SweepReport
export type DecisionStore = TransactionTypes.DecisionStore

return {
    -- The core.
    createPlayerData = createPlayerData,
    -- The services over the engine with the game's own sinks, for `services` in the options:
    -- `createRobloxServices({ count = ..., fail = ..., log = ... })`.
    createRobloxServices = createRobloxServices,
    bindPlayers = bindPlayers,
    buildName = buildName,
    parseName = parseName,
    -- The key patterns to declare for Roblox's automatic erasure, from the manifest (N6).
    erasurePatterns = erasurePatterns,
    -- Every template to declare for Roblox's automatic erasure: the key templates of the profiles
    -- and one data store template per store of players, for their slots and member records (N6, N7).
    generateErasureTemplates = generateErasureTemplates,
    -- Between a subject (a profile, a world, a slot, a member record) and the id the calls take (N7).
    idOf = idOf,
    subjectOf = subjectOf,
    -- What a listing of a player's own store finds that the index does not say, and the reverse (N8).
    reconcileRecords = reconcileRecords,
    -- A total summed over the items of a list, cached per frozen item (A10, design 19.3).
    perItem = perItem,
    -- Ends a match on `result.reason`: a reason the match forgot is an error of the analysis (A13).
    exhaustiveMatch = exhaustiveMatch,
    -- Developer products: the purchase id and the grant in one write (T5).
    createReceipts = createReceipts,
    -- Game passes: a permanent good granted once, only on a pass that was bought (T7).
    createGamePasses = createGamePasses,
    -- Gifts and every other transfer from one record to another, through the inbox (T3).
    createInbox = createInbox,
    -- A developer product one player buys for another, sent through the inbox (A33).
    createGifts = createGifts,
    -- Admin and support orders on a record held anywhere or by nobody, applied once by its owner,
    -- a hold on value, and refunds (T3, X4, T6).
    createOrders = createOrders,
    -- For a tool: delivers what an outbox left behind (T3).
    sweepOutbox = sweepOutbox,
    -- Trades between records this server holds, all or nothing (T2).
    createTransactions = createTransactions,
    -- For a tool: clears orphan transactions (T6).
    sweepTransactions = sweepTransactions,
    -- Data several servers write at once with no owner: a guild, a global counter (P6, design 34).
    createShared = createShared,
    -- Features a game turns off live (X1).
    createSwitches = createSwitches,
    -- Items dropped on the ground and picked up by someone else (T1); built on the inbox.
    createDrops = createDrops,
    -- Text a player wrote, stored raw and filtered at display (E11).
    createPlayerText = createPlayerText,
    createRobloxTextFilter = createRobloxTextFilter,
    -- One event per operation applied, handed to a sink in batches (I2, I5).
    createAudit = createAudit,
    createAnalyticsSink = createAnalyticsSink,
    -- The economy events of AnalyticsService one audit event stands for (I5); pure.
    mapEconomyEvents = mapEconomyEvents,
    -- Codecs of Roblox datatypes and their combinators, for the `codec` of a slice (S4).
    codecs = codecs,
    -- Runs a function that must not yield (A12): `noYield` raises "Yielding is not allowed"
    -- with the stack when it yields, and its rest never runs; `callGame(true, fn, ...)` answers
    -- the failure first instead, as the library does for every function of the game it calls.
    noYield = noYield,
    callGame = callGame,
    -- Every page of a data store listing, with a retry per page (ListKeysAsync, ListVersionsAsync).
    readPages = readPages,
}
