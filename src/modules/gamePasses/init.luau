-- The entry of the game-pass module (requirement T7): a free trial never becomes a permanent good.
-- A game requires this folder, never a file inside it.
local GamePassTypes = require("@self/GamePassTypes")
local createGamePasses = require("@self/createGamePasses")

export type GamePasses = GamePassTypes.GamePasses
export type Config = GamePassTypes.Config
export type Check = GamePassTypes.Check
export type Ownership = GamePassTypes.Ownership
export type Status = GamePassTypes.Status

return table.freeze({
    createGamePasses = createGamePasses,
})
