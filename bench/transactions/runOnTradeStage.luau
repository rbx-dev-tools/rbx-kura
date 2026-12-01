-- Runs the body of a spec as the director of a fresh world, with the stage of the transaction
-- scenarios, then stops every server so the world can end, also when the body threw: a server
-- left running saves for ever, and the world would never end. A failed expectation or a thread
-- that threw fails the caller. Returns the world, for what the keys hold afterwards.
local TradeTypes = require("./TradeTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTradeStage = require("./createTradeStage")
local runInWorld = require("../spec/runInWorld")
local safeRun = require("../../src/libraries/safeRun")

local function runOnTradeStage(
    seed: number,
    body: (stage: TradeTypes.Stage) -> (),
    library: TradeTypes.Library?
): WorldTypes.World
    local problem: string? = nil
    local world = runInWorld(seed, function(made: WorldTypes.World)
        local stage = createTradeStage(made, library or "ours")
        local failure = safeRun(function()
            body(stage)
        end)
        problem = if failure then failure.traceback else nil
        for _, server in made.servers do
            server.crash()
        end
    end)
    if problem ~= nil then
        error(problem, 0)
    end
    return world
end

return runOnTradeStage
