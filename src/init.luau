-- rbx-playerdata: the public table, re-exports only. A game builds one instance with
-- `createPlayerData(services, config)` and declares its slices and operations on it.
-- What its specs use is the entry `testing/` (`init.luau` there), which this file does not load.
--
-- The modules are entries of their own, which this file does not load either, so a game loads the
-- code of the modules it turns on and nothing else (docs/concepts/modules.md):
--
--   modules/receipts      createReceipts                 (T5)
--   modules/gamePasses    createGamePasses               (T7)
--   modules/inbox         createInbox, sweepOutbox       (T1, T3)
--   modules/drops         createDrops                    (T4)
--   modules/transactions  createTransactions, sweepTransactions (T2, T6)
--   modules/audit         createAudit, createAnalyticsSink, mapEconomyEvents (A4, I2, I5)
--   modules/switches      createSwitches                 (X1)
--   modules/playerText    createPlayerText, createRobloxTextFilter (E11)
--   modules/codecs        the codecs of Roblox datatypes (S4)
--   testing               createMemoryWorld, checkDeclarations (A8, A15), for specs only
--
-- `require(PlayerData.modules.receipts)` in a game, `require("@self/modules/receipts")` here.
local NamingTypes = require("@self/core/naming/NamingTypes")
local PlayerDataTypes = require("@self/PlayerDataTypes")
local ServiceTypes = require("@self/core/services/ServiceTypes")
local bindPlayers = require("@self/core/store/bindPlayers")
local buildName = require("@self/core/naming/buildName")
local createPlayerData = require("@self/core/store/createPlayerData")
local createRobloxServices = require("@self/core/services/createRobloxServices")
local erasurePatterns = require("@self/core/naming/erasurePatterns")
local parseName = require("@self/core/naming/parseName")
local perItem = require("@self/core/slices/perItem")
local readPages = require("@self/libraries/readPages")

export type PlayerData = PlayerDataTypes.PlayerData
export type Config = PlayerDataTypes.Config
export type Id = PlayerDataTypes.Id
export type Cleanup = PlayerDataTypes.Cleanup
export type Result<R> = PlayerDataTypes.Result<R>
export type Reason = PlayerDataTypes.Reason
export type Failure = PlayerDataTypes.Failure
export type SaveOutcome = PlayerDataTypes.SaveOutcome
export type TeleportRefusal = PlayerDataTypes.TeleportRefusal
export type Slice<T> = PlayerDataTypes.Slice<T>
export type SliceDefinition<T> = PlayerDataTypes.SliceDefinition<T>
export type Operation<A, R> = PlayerDataTypes.Operation<A, R>
export type OperationDefinition<T, A, R> = PlayerDataTypes.OperationDefinition<T, A, R>
export type Migration = PlayerDataTypes.Migration
export type RecordMigration = PlayerDataTypes.RecordMigration
export type Codec<T> = PlayerDataTypes.Codec<T>
export type Step = PlayerDataTypes.Step
export type Session = PlayerDataTypes.Session
export type Applied = PlayerDataTypes.Applied
export type Request = PlayerDataTypes.Request
export type AllowHook = PlayerDataTypes.AllowHook
export type Pending<R> = PlayerDataTypes.Pending<R>
-- What a module is built on (design 11.1).
export type Plugin = PlayerDataTypes.Plugin
export type Host = PlayerDataTypes.Host
export type SaveContext = PlayerDataTypes.SaveContext
export type Moved = PlayerDataTypes.Moved
export type Services = ServiceTypes.Services
export type Name = NamingTypes.Name

return {
    createPlayerData = createPlayerData,
    createRobloxServices = createRobloxServices,
    bindPlayers = bindPlayers,
    buildName = buildName,
    parseName = parseName,
    -- The key patterns to declare for Roblox's automatic erasure, from the manifest (N6).
    erasurePatterns = erasurePatterns,
    -- A total summed over the items of a list, cached per frozen item (A10, design 19.3).
    perItem = perItem,
    -- Every page of a data store listing, with a retry per page (ListKeysAsync, ListVersionsAsync).
    readPages = readPages,
}
