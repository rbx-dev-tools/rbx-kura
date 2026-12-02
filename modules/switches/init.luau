-- The switches module of Kura, a package of its own (docs/installation.md).
-- Features a game turns off live (X1), and the pairs of versions a two-step rollout writes.
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Switches = require(ServerStorage.Packages.Switches)
--   local switches = Switches.create(store, { defaults = { shop = true } })
--
-- Every type of `SwitchTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local SwitchTypes = require("@self/SwitchTypes")
local createSwitches = require("@self/createSwitches")

export type Cleanup = SwitchTypes.Cleanup
export type Ports = SwitchTypes.Ports
export type Config = SwitchTypes.Config
export type Switches = SwitchTypes.Switches

return table.freeze({
    -- Features a game turns off live (X1), and the pairs of versions a two-step rollout writes.
    create = createSwitches,
})
