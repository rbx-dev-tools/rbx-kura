-- Types of the adapter of this repository's core (`createPlayerDataAdapter`).
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")

-- Every operation of `gameOperations`, declared as a named operation of the core, by its name.
export type CoreOperations = { [string]: PlayerDataTypes.Operation<GameTypes.OperationArgs, boolean> }

-- The members of the library the modules that move value give it (`createCoreModules`).
export type CoreModules = {
    send: AdapterTypes.Send,
    transact: (steps: { AdapterTypes.Step }) -> AdapterTypes.TransactOutcome,
    drops: AdapterTypes.Drops,
}

return nil
