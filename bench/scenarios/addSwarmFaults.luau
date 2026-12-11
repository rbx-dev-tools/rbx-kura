-- Turns on, for the whole run, the faults of a swarm that act on every data store call (errors,
-- committed errors, late commits, delays, transforms run again), the floor of the cache's lifetime
-- and the loss of messages, at the levels the seed drew. Records the levels in the history
-- (`swarm`), so a replay says which faults were on. What a story does at its own steps (crashes,
-- freezes, outages, clock jumps) is left to the story.
local SwarmFormat = require("./SwarmFormat")
local SwarmTypes = require("./SwarmTypes")
local WorldTypes = require("../sim/WorldTypes")
local atLevel = require("./atLevel")

local function addSwarmFaults(world: WorldTypes.World, swarm: SwarmTypes.Swarm)
    world.history.record({
        kind = "swarm",
        detail = table.concat({
            `error={swarm.error}`,
            `committedError={swarm.committedError}`,
            `lateCommit={swarm.lateCommit}`,
            `delay={swarm.delay}`,
            `freeze={swarm.freeze}`,
            `crash={swarm.crash}`,
            `cache={swarm.cache}`,
            `messageLoss={swarm.messageLoss}`,
            `rerunTransform={swarm.rerunTransform}`,
            `clockJump={swarm.clockJump}`,
        }, " "),
    })
    local faults = world.faults
    if swarm.error ~= "off" then
        faults.add({ kind = "error", chance = atLevel(SwarmFormat.ERROR_CHANCE, swarm.error) })
    end
    if swarm.committedError ~= "off" then
        faults.add({
            kind = "committedError",
            chance = atLevel(SwarmFormat.COMMITTED_ERROR_CHANCE, swarm.committedError),
        })
    end
    if swarm.lateCommit ~= "off" then
        faults.add({ kind = "lateCommit", chance = atLevel(SwarmFormat.LATE_COMMIT_CHANCE, swarm.lateCommit) })
    end
    if swarm.delay ~= "off" then
        faults.add({
            kind = "delay",
            chance = atLevel(SwarmFormat.DELAY_CHANCE, swarm.delay),
            seconds = atLevel(SwarmFormat.DELAY_SECONDS, swarm.delay),
        })
    end
    if swarm.rerunTransform ~= "off" then
        faults.add({ kind = "rerunTransform", chance = atLevel(SwarmFormat.RERUN_CHANCE, swarm.rerunTransform) })
    end
    if swarm.cache ~= "off" then
        world.cache.lifetime.min = atLevel(SwarmFormat.CACHE_MIN_SECONDS, swarm.cache)
    end
    world.messaging.setLossChance(atLevel(SwarmFormat.MESSAGE_LOSS, swarm.messageLoss))
end

return addSwarmFaults
