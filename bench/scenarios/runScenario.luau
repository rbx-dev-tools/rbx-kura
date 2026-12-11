-- Runs one scenario for one seed against one adapter and returns the world with its history.
--
-- After the script, the run is brought to rest the same way every time, so the final state can be
-- judged: the servers that are still frozen never come back (they are crashed), every running
-- server shuts down as Roblox would shut it down (PlayerRemoving for everyone, then BindToClose),
-- and the services are left a minute to finish what was already sent. That is the `rest` the checks
-- judge; an adapter with a sweep then has every player come back once and its sweep run
-- (`restPass`), which only T6 and the conservation of value judge.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("./ScenarioTypes")
local SimFormat = require("../sim/SimFormat")
local abandonRun = require("./abandonRun")
local createPlatform = require("../game/createPlatform")
local createStage = require("./createStage")
local createWorld = require("../sim/createWorld")
local missingCapability = require("./missingCapability")
local restPass = require("./restPass")
local watchTakeovers = require("./watchTakeovers")

-- A run that has not come to rest after this much virtual time is stuck.
local LIMIT_SECONDS = 48 * 3600

local function runScenario(
    scenario: ScenarioTypes.Scenario,
    adapter: AdapterTypes.Adapter,
    seed: number,
    options: ScenarioTypes.RunOptions?
): ScenarioTypes.RunResult
    local world = createWorld(seed, if options ~= nil then { scenarioRandom = options.scenarioRandom } else nil)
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
        restPass(world, platform, adapter)
        finished = true
    end)
    -- The guard only reads the host's clock and heap and never touches the world, so it changes
    -- nothing in a run that stays within its limits.
    local limits = if options ~= nil and options.limits ~= nil then options.limits else SimFormat.RUN_LIMITS
    local started = os.clock()
    scheduler.run(LIMIT_SECONDS, function()
        local elapsed = os.clock() - started
        if elapsed > limits.seconds then
            abandonRun({ kind = "timeLimit", scenario = scenario.name, seed = seed, seconds = elapsed })
        end
        local heapMB = gcinfo() / 1024
        if heapMB > limits.heapMB then
            abandonRun({ kind = "heapLimit", scenario = scenario.name, seed = seed, megabytes = heapMB })
        end
    end)
    if not finished then
        abandonRun({ kind = "notAtRest", scenario = scenario.name, seed = seed, virtualSeconds = LIMIT_SECONDS })
    end

    result.applicable = true
    result.seconds = endedAt
    result.steps = scheduler.steps()
    return result
end

return runScenario
