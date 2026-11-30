-- Runs `body` as the scenario thread of a fresh world and steps the world until nothing is left to
-- run (or until `untilTime`). A thread that threw fails the caller, with its traceback.
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local createWorld = require("../sim/createWorld")

local function runInWorld(
    seed: number,
    body: (world: WorldTypes.World) -> (),
    options: WorldTypes.WorldOptions?,
    untilTime: number?
): WorldTypes.World
    local world = createWorld(seed, options)
    local finished = false
    world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
        body(world)
        finished = true
    end)
    world.scheduler.run(untilTime)
    local failure = world.scheduler.failures[1]
    if failure ~= nil then
        error(`a thread of {failure.owner} threw at {failure.at}: {failure.message}`, 0)
    end
    if not finished and untilTime == nil then
        error("the scenario thread never finished: it waits on something that cannot happen", 0)
    end
    return world
end

return runInWorld
