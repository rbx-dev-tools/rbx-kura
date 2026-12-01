-- The entry of the drops module (requirements T4, I1): items a player leaves on the ground for
-- another to pick up. A game requires this folder, never a file inside it.
local DropTypes = require("@self/DropTypes")
local createDrops = require("@self/createDrops")

export type Drops = DropTypes.Drops
export type Config = DropTypes.Config
export type Kind = DropTypes.Kind
export type KindDefinition = DropTypes.KindDefinition

return table.freeze({
    createDrops = createDrops,
})
