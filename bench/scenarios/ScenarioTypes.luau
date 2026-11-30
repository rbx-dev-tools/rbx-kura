-- Types of the scenarios: the stories every library is run through, one seed at a time.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("../game/GameTypes")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")

-- What a scenario script works with. It runs as the director thread of the world.
export type Stage = {
    world: WorldTypes.World,
    platform: GameTypes.Platform,
    adapter: AdapterTypes.Adapter,
    -- The scenario's own random source.
    random: SimTypes.Prng,
    -- Starts a server and its game.
    server: (name: string, options: WorldTypes.ServerOptions?) -> WorldTypes.Server,
    -- Makes a player act now, on a thread of the server.
    act: (server: string, userId: number, action: string) -> (),
    -- Lets true seconds pass.
    sleep: (seconds: number) -> (),
    -- Waits until the game of `server` serves the player, or until `timeout` seconds passed.
    -- Returns whether it does.
    waitServed: (userId: number, server: string, timeout: number) -> boolean,
}

export type Scenario = {
    name: string,
    -- One line for the tables of the documentation.
    summary: string,
    -- Requirement ids the scenario is there for.
    proves: { string },
    -- True when the scenario only makes sense for a library with transactions across keys.
    needsTransact: boolean,
    run: (stage: Stage) -> (),
}

export type RunResult = {
    scenario: string,
    adapter: AdapterTypes.Adapter,
    seed: number,
    world: WorldTypes.World,
    -- False when the adapter lacks a capability the scenario needs: nothing was run.
    applicable: boolean,
    -- Virtual seconds the run covered and scheduler steps it took.
    seconds: number,
    steps: number,
}

return nil
