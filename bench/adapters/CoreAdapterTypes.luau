-- Types of the adapter of this repository's core (`createKuraAdapter`).
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local WorldTypes = require("../sim/WorldTypes")

-- Every operation of `gameOperations`, declared as a named operation of the core, by its name.
export type CoreOperations = { [string]: KuraTypes.Operation<GameTypes.OperationArgs, boolean> }

-- The core started on one server with the slice and the operations of a build: its services, the
-- instance, the game's slice, its operations. What the adapter and its tools (`createCoreTools`) both start.
export type Start = (
    server: WorldTypes.Server,
    options: AdapterTypes.BootOptions
) -> (ServiceTypes.Services, KuraTypes.Store, KuraTypes.Slice<GameTypes.GameData>, CoreOperations)

-- The members of the library the modules that move value give it (`createCoreModules`).
export type CoreModules = {
    send: AdapterTypes.Send,
    transact: (steps: { AdapterTypes.Step }) -> AdapterTypes.TransactOutcome,
    drops: AdapterTypes.Drops,
}

-- The one slice of a world record of the test game (capability `worlds`): a counter its holder
-- adds to.
export type WorldState = { ticks: number }

return nil
