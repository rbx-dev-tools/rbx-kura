-- The shared module of Kura, a package of its own (docs/installation.md).
-- Data the players of several servers write together with no owner: a guild, its bank (P6,
-- design 34). One `create` per kind of shared data.
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Shared = require(ServerStorage.Packages.Shared)
--   local guilds = Shared.create(store, { kind = "guild", default = { bank = 0 } })
--
-- The types a game names are exported here; the module's other types are its own, outside
-- the 1.0 promise. The module reaches the core only through the entry of Kura, as a
-- third-party plug-in would (design 11.1).
local SharedTypes = require("@self/SharedTypes")
local createShared = require("@self/createShared")

export type Definition<T> = SharedTypes.Definition<T>
export type OperationDefinition<T, A, R> = SharedTypes.OperationDefinition<T, A, R>
export type PlayerSide<A> = SharedTypes.PlayerSide<A>
export type Operation<A, R, T> = SharedTypes.Operation<A, R, T>
export type Shared<T> = SharedTypes.Shared<T>

return table.freeze({
    -- Data the players of several servers write together with no owner: a guild, its bank (P6,
    -- design 34). One `create` per kind of shared data.
    create = createShared,
})
