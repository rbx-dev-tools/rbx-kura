-- Runs one transfer scenario for one seed: a fresh world, the story as its director thread, then
-- the rest that every run ends with. Everything random comes from the seed, so a seed that fails
-- fails the same way when run again.
local SimFormat = require("../sim/SimFormat")
local TransferTypes = require("./TransferTypes")
local createTransferStage = require("./createTransferStage")
local createWorld = require("../sim/createWorld")
local restTransfers = require("./restTransfers")
local safeRun = require("../../src/libraries/safeRun")
local watchQuotas = require("./watchQuotas")

local function runTransferScenario(scenario: TransferTypes.Scenario, seed: number): TransferTypes.RunResult
    local world = createWorld(seed)
    local stage = createTransferStage(world, scenario.limits)
    local quotaBreaches = watchQuotas(world, scenario.limits)
    local rested = false
    world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        -- A story that throws must still stop its servers, or the world never ends.
        local failure = safeRun(function()
            scenario.run(stage)
            rested = restTransfers(stage)
        end)
        for _, server in world.servers do
            server.crash()
        end
        if failure ~= nil then
            table.insert(
                world.scheduler.failures,
                { at = world.scheduler.now(), owner = "director", message = failure.traceback }
            )
        end
    end)
    world.scheduler.run()
    local counters: { [string]: number } = {}
    for _, node in stage.nodes do
        for name, amount in node.core.counters do
            counters[name] = (counters[name] or 0) + amount
        end
    end
    return {
        scenario = scenario.name,
        seed = seed,
        world = world,
        started = stage.started,
        quotaBreaches = quotaBreaches,
        rested = rested,
        counters = counters,
        seconds = world.scheduler.now(),
        steps = world.scheduler.steps(),
    }
end

return runTransferScenario
