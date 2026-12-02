-- The drops module of Kura, a package of its own (docs/installation.md).
-- Items dropped on the ground and picked up by someone else (T1), built on the inbox.
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Drops = require(ServerStorage.Packages.Drops)
--   local drops = Drops.create(store, inbox, { item = itemSlice })
--
-- Every type of `DropTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local DropTypes = require("@self/DropTypes")
local createDrops = require("@self/createDrops")

export type KindDefinition<A, D, R> = DropTypes.KindDefinition<A, D, R>
export type Stored = DropTypes.Stored
export type Kind<A> = DropTypes.Kind<A>
export type Grounded = DropTypes.Grounded
export type Dropped = DropTypes.Dropped
export type State = DropTypes.State
export type Config = DropTypes.Config
export type Drops = DropTypes.Drops

return table.freeze({
    -- Items dropped on the ground and picked up by someone else (T1), built on the inbox.
    create = createDrops,
})
