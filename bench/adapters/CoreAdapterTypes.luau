-- Types of the adapter of this repository's core (`createPlayerDataAdapter`).
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local WorldTypes = require("../sim/WorldTypes")

-- Every operation of `gameOperations`, declared as a named operation of the core, by its name.
export type CoreOperations = { [string]: PlayerDataTypes.Operation<GameTypes.OperationArgs, boolean> }

-- The core started on one server with the slice and the operations of a build: its services, the
-- instance, the game's slice, its operations, and the records beyond the profile (none in the
-- unlocked mode). What the adapter and its tools (`createCoreTools`) both start.
export type Start = (
    server: WorldTypes.Server,
    options: AdapterTypes.BootOptions
) -> (
    ServiceTypes.Services,
    PlayerDataTypes.PlayerData,
    PlayerDataTypes.Slice<GameTypes.GameData>,
    CoreOperations,
    GameTypes.RecordsPort?
)

-- The members of the library the modules that move value give it (`createCoreModules`).
export type CoreModules = {
    send: AdapterTypes.Send,
    transact: (steps: { AdapterTypes.Step }) -> AdapterTypes.TransactOutcome,
    drops: AdapterTypes.Drops,
}

return nil
