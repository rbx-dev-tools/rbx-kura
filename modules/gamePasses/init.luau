-- The gamePasses module of Kura, a package of its own (docs/installation.md).
-- Game passes: a permanent good granted once, only on a pass that was bought (T7).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local GamePasses = require(ServerStorage.Packages.GamePasses)
--   local passes = GamePasses.create(store, { passes = { [1234567890] = grantVip } })
--
-- Every type of `GamePassTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local GamePassTypes = require("@self/GamePassTypes")
local createGamePasses = require("@self/createGamePasses")

export type Ownership = GamePassTypes.Ownership
export type Check = GamePassTypes.Check
export type Status = GamePassTypes.Status
export type Config = GamePassTypes.Config
export type Grant = GamePassTypes.Grant
export type SessionState = GamePassTypes.SessionState
export type GamePasses = GamePassTypes.GamePasses

return table.freeze({
    -- Game passes: a permanent good granted once, only on a pass that was bought (T7).
    create = createGamePasses,
})
