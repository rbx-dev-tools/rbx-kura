-- Runs one transaction scenario for one seed and one library: a fresh world, the story as its
-- director thread, then the rest that every run ends with. Everything random comes from the
-- seed, so a seed that fails fails the same way when run again.
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local TradeTypes = require("./TradeTypes")
local createTradeStage = require("./createTradeStage")
local createWorld = require("../sim/createWorld")
local restTrades = require("./restTrades")
local safeRun = require("../../src/libraries/safeRun")
local watchOwners = require("./watchOwners")

local function runTradeScenario(
    scenario: TradeTypes.Scenario,
    library: TradeTypes.Library,
    seed: number,
    -- The scenario's stream, in place of the seed's: an explored stream or a tape (`bench/explore`).
    scenarioRandom: SimTypes.Prng?
): TradeTypes.RunResult
    local world = createWorld(seed, { scenarioRandom = scenarioRandom })
    local stage = createTradeStage(world, library)
    local ownerBreaches = watchOwners(world)
    local late: { [string]: string } = {}
    local rested = false
    world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        -- A story that throws must still stop its servers, or the world never ends.
        local thrown = safeRun(function()
            scenario.run(stage)
            rested = restTrades(stage, late)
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
    local counters: { [string]: number } = {}
    local function add(from: { [string]: number })
        for name, amount in from do
            counters[name] = (counters[name] or 0) + amount
        end
    end
    for _, node in stage.nodes do
        add(node.base.core.counters)
        local split = node.split
        if split ~= nil then
            add(split.core.counters)
        end
        for _, extra in node.extras do
            add(extra.core.counters)
        end
    end
    return {
        scenario = scenario.name,
        library = library,
        seed = seed,
        world = world,
        trades = stage.trades,
        creations = stage.creations,
        shop = stage.shop,
        late = late,
        violations = stage.violations,
        ownerBreaches = ownerBreaches,
        rested = rested,
        counters = counters,
        seconds = world.scheduler.now(),
        steps = world.scheduler.steps(),
    }
end

return runTradeScenario
