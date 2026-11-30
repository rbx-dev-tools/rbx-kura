-- Runs one scenario for one seed against one adapter and returns the world with its history.
--
-- After the script, the run is brought to rest the same way every time, so the final state can be
-- judged: the servers that are still frozen never come back (they are crashed), every running
-- server shuts down as Roblox would shut it down (PlayerRemoving for everyone, then BindToClose),
-- and the services are left a minute to finish what was already sent.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local createPlatform = require("../game/createPlatform")
local createWorld = require("../sim/createWorld")

-- A run that has not come to rest after this much virtual time is stuck.
local LIMIT_SECONDS = 48 * 3600

local function runScenario(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    seed: number
): ScenarioTypes.RunResult
    local world = createWorld(seed)
    local platform = createPlatform(world, adapter)
    local scheduler = world.scheduler
    local finished = false
    local endedAt = 0

    if scenario.needsTransact and not adapter.hasTransactions then
        return {
            scenario = scenario.name,
            adapter = adapter,
            seed = seed,
            world = world,
            applicable = false,
            seconds = 0,
            steps = 0,
        }
    end

    local stage: ScenarioTypes.Stage = {
        world = world,
        platform = platform,
        adapter = adapter,
        random = world.scenarioRandom,
        server = function(name: string, options: WorldTypes.ServerOptions?): WorldTypes.Server
            local server = world.addServer(name, options)
            platform.gameOf(name)
            return server
        end,
        act = function(server: string, userId: number, action: string)
            scheduler.spawn(server, platform.gameOf(server).act, userId, action)
        end,
        sleep = world.sleep,
        waitServed = function(userId: number, server: string, timeout: number): boolean
            local deadline = scheduler.now() + timeout
            local game = platform.gameOf(server)
            while not game.isServing(userId) and scheduler.now() < deadline do
                world.sleep(0.25)
            end
            return game.isServing(userId)
        end,
    }

    scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        world.history.record({ kind = "scenarioStart", detail = scenario.name })
        scenario.run(stage)
        world.history.record({ kind = "scenarioEnd" })
        for _, server in world.servers do
            if server.status() == "frozen" then
                server.crash()
            end
        end
        for _, server in world.servers do
            if server.status() == "running" then
                scheduler.spawn(SimFormat.DIRECTOR_OWNER, platform.gameOf(server.name).shutdown)
            end
        end
        world.sleep(SimFormat.BIND_TO_CLOSE_SECONDS + 60)
        world.history.record({ kind = "rest" })
        endedAt = scheduler.now()
        finished = true
    end)
    scheduler.run(LIMIT_SECONDS)
    if not finished then
        error(`scenario {scenario.name}, seed {seed}: the run did not come to rest in {LIMIT_SECONDS} virtual seconds`)
    end

    return {
        scenario = scenario.name,
        adapter = adapter,
        seed = seed,
        world = world,
        applicable = true,
        seconds = endedAt,
        steps = scheduler.steps(),
    }
end

return runScenario
