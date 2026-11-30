-- Runs `body` as the director of a fresh world, then checks the history it left as if a scenario
-- had run. A spec uses it to hand a check the exact events and writes a rule is about, when no
-- adapter of the bench breaks that rule by itself.
local AdapterTypes = require("../adapters/AdapterTypes")
local InvariantTypes = require("../invariants/InvariantTypes")
local WorldTypes = require("../sim/WorldTypes")
local checkHistory = require("../invariants/checkHistory")
local runInWorld = require("./runInWorld")

local function checkSynthetic(
    adapter: AdapterTypes.Adapter,
    lossless: boolean,
    body: (world: WorldTypes.World) -> ()
): InvariantTypes.Report
    local world = runInWorld(1, body)
    return checkHistory({
        scenario = "synthetic",
        adapter = adapter,
        seed = 1,
        world = world,
        lossless = lossless,
        applicable = true,
        missing = nil,
        seconds = world.scheduler.now(),
        steps = world.scheduler.steps(),
    })
end

return checkSynthetic
