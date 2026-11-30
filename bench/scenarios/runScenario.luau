-- Runs one scenario for one seed against one adapter and returns the world with its history.
--
-- After the script, the run is brought to rest the same way every time, so the final state can be
-- judged: the servers that are still frozen never come back (they are crashed), every running
-- server shuts down as Roblox would shut it down (PlayerRemoving for everyone, then BindToClose),
-- and the services are left a minute to finish what was already sent.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SimFormat = require("../sim/SimFormat")
local createPlatform = require("../game/createPlatform")
local createStage = require("./createStage")
local createWorld = require("../sim/createWorld")
local missingCapability = require("./missingCapability")
local watchTakeovers = require("./watchTakeovers")

-- A run that has not come to rest after this much virtual time is stuck.
local LIMIT_SECONDS = 48 * 3600

local function runScenario(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    seed: number,
    options: ScenarioTypes.RunOptions?
): ScenarioTypes.RunResult
    local world = createWorld(seed)
    if options ~= nil and options.cacheOff then
        world.cache.lifetime.min, world.cache.lifetime.max = 0, 0
    end
    local platform = createPlatform(world, adapter)
    local scheduler = world.scheduler
    local finished = false
    local endedAt = 0
    local result: ScenarioTypes.RunResult = {
        scenario = scenario.name,
        adapter = adapter,
        seed = seed,
        world = world,
        lossless = scenario.lossless,
        applicable = false,
        missing = missingCapability(scenario, adapter),
        seconds = 0,
        steps = 0,
    }
    if result.missing ~= nil then
        return result
    end

    watchTakeovers(world, platform, adapter)
    local stage = createStage(world, platform, adapter)
    scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        world.history.record({ kind = "scenarioStart", detail = scenario.name })
        scenario.run(stage)
        world.history.record({ kind = "scenarioEnd" })
        for _, server in world.servers do
            -- The machine of the tools is not a game server: it just stops.
            if server.status() == "frozen" or server.name == SimFormat.TOOLS_OWNER then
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

    result.applicable = true
    result.seconds = endedAt
    result.steps = scheduler.steps()
    return result
end

return runScenario
