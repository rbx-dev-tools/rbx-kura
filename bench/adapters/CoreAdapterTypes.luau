-- Types of the adapter of this repository's core (`createPlayerDataAdapter`).
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")

-- Every operation of `gameOperations`, declared as a named operation of the core, by its name.
export type CoreOperations = { [string]: PlayerDataTypes.Operation<GameTypes.OperationArgs, boolean> }

return nil
