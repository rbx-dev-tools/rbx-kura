-- The shared module of Kura, a package of its own (docs/installation.md).
-- Data the players of several servers write together with no owner: a guild, its bank (P6,
-- design 34). One `create` per kind of shared data.
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Shared = require(ServerStorage.Packages.Shared)
--   local guilds = Shared.create(store, { kind = "guild", default = { bank = 0 } })
--
-- Every type of `SharedTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local SharedTypes = require("@self/SharedTypes")
local createShared = require("@self/createShared")

export type Definition<T> = SharedTypes.Definition<T>
export type OperationDefinition<T, A, R> = SharedTypes.OperationDefinition<T, A, R>
export type PlayerSide<A> = SharedTypes.PlayerSide<A>
export type Operation<A, R, T> = SharedTypes.Operation<A, R, T>
export type Shared<T> = SharedTypes.Shared<T>
export type WriterLog = SharedTypes.WriterLog
export type Refusal = SharedTypes.Refusal
export type Stored = SharedTypes.Stored
export type Sent = SharedTypes.Sent
export type Answer = SharedTypes.Answer
export type Rules = SharedTypes.Rules
export type Declared = SharedTypes.Declared
export type Intent = SharedTypes.Intent
export type Zone = SharedTypes.Zone
export type Waiting = SharedTypes.Waiting
export type Queue = SharedTypes.Queue
export type Seen = SharedTypes.Seen
export type State = SharedTypes.State

return table.freeze({
    -- Data the players of several servers write together with no owner: a guild, its bank (P6,
    -- design 34). One `create` per kind of shared data.
    create = createShared,
})
