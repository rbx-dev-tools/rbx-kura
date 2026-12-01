-- Types of the instances the specs of the core start (`startInstance`).
local ControlTypes = require("../../src/core/control/ControlTypes")
local PlayerDataTypes = require("../../src/PlayerDataTypes")
local TestingTypes = require("../../src/testing/TestingTypes")

-- An instance of the library on one server of a new memory world: the environment it runs in,
-- and what the spec adds by hand to the clock of `os.clock` (`time.now`), to time a copy.
export type Started = {
    playerData: PlayerDataTypes.PlayerData,
    world: TestingTypes.MemoryWorld,
    time: { now: number },
}

-- The options a spec gives the instance, checked by the instance itself at run time (C2).
export type Options = { [string]: unknown }

-- Where the instance runs (C4).
export type Environment = ControlTypes.Environment

return nil
