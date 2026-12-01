-- rbx-playerdata: the public table, re-exports only. A game builds one instance with
-- `createPlayerData(services, config)` and declares its slices and operations on it.
-- What its specs use is the entry `testing/` (`init.luau` there), which this file does not load.
local NamingTypes = require("@self/core/naming/NamingTypes")
local PlayerDataTypes = require("@self/PlayerDataTypes")
local ServiceTypes = require("@self/core/services/ServiceTypes")
local bindPlayers = require("@self/core/store/bindPlayers")
local buildName = require("@self/core/naming/buildName")
local callGame = require("@self/libraries/callGame")
local createPlayerData = require("@self/core/store/createPlayerData")
local createRobloxServices = require("@self/core/services/createRobloxServices")
local noYield = require("@self/libraries/noYield")
local parseName = require("@self/core/naming/parseName")
local perItem = require("@self/core/slices/perItem")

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
    -- A total summed over the items of a list, cached per frozen item (A10, design 19.3).
    perItem = perItem,
    -- Runs a function that must not yield (A12): `noYield` raises "Yielding is not allowed"
    -- with the stack when it yields, and its rest never runs; `callGame(true, fn, ...)` answers
    -- the failure first instead, as the library does for every function of the game it calls.
    noYield = noYield,
    callGame = callGame,
}
