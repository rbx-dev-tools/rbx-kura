-- Runs the mining scenario (`miningCommit`) for one seed and one library: SERVERS servers take
-- the world in turn (each may crash at any write, see some writes fail or answer Unknown, lose
-- all its players at once, shut down), then the run comes to rest and the keys are checked.
-- Everything random comes from the seed, so a seed that fails fails the same way when run again.
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local SimFormat = require("../sim/SimFormat")
local checkMining = require("./checkMining")
local createMiningStage = require("./createMiningStage")
local createWorld = require("../sim/createWorld")
local playServer = require("./playServer")
local restMining = require("./restMining")
local safeRun = require("../../src/libraries/safeRun")

local function runMiningScenario(library: MiningTypes.Library, seed: number): MiningTypes.RunResult
    local world = createWorld(seed)
    local random = world.scenarioRandom
    local choices = MiningFormat.RENEW_CHOICES
    local function draw(): number
        return choices[random.integer(1, #choices)]
    end
    local renewals: MiningTypes.Renewals = if random.chance(0.5)
        then table.clone(MiningFormat.LAYOUT_RENEWALS)
        else { players = draw(), worlds = draw(), regions = draw() }
    local stage = createMiningStage(world, library, renewals)
    local writes: { [string]: number } = {}
    local minutes = 0
    local rested = false
    world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        -- A story that throws must still stop its servers, or the world never ends.
        local thrown = safeRun(function()
            for index = 1, MiningFormat.SERVERS do
                minutes += playServer(stage, index, writes)
            end
            rested = restMining(stage)
        end)
        for _, server in world.servers do
            server.crash()
        end
        if thrown ~= nil then
            table.insert(
                world.scheduler.failures,
                { at = world.scheduler.now(), owner = "director", message = thrown.traceback }
            )
        end
    end)
    world.scheduler.run()

    local violations: { MiningTypes.Violation } = {}
    for _, failure in world.scheduler.failures do
        table.insert(violations, {
            id = "CHECK",
            rule = "a thread threw",
            detail = `{failure.owner} at {string.format("%.1f", failure.at)}: {failure.message}`,
        })
    end
    if not rested then
        table.insert(
            violations,
            { id = "CHECK", rule = "the run did not come to rest", detail = "a record is held or pending" }
        )
    end
    local blocks = checkMining(world, violations)
    stage.counters["blocks"] = blocks
    return {
        library = library,
        seed = seed,
        world = world,
        violations = violations,
        rested = rested,
        renewals = renewals,
        counters = stage.counters,
        writes = writes,
        playMinutes = minutes,
        seconds = world.scheduler.now(),
    }
end

return runMiningScenario
