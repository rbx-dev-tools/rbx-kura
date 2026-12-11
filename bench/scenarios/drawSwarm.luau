-- Draws the level of each kind of fault for one seed of a swarm soup, from the scenario's own
-- stream, always in the same order, with the weights of `SwarmFormat.WEIGHTS`.
local SimTypes = require("../sim/SimTypes")
local SwarmFormat = require("./SwarmFormat")
local SwarmTypes = require("./SwarmTypes")

local function drawSwarm(random: SimTypes.Prng): SwarmTypes.Swarm
    local weights = SwarmFormat.WEIGHTS
    local total = weights.off + weights.low + weights.mid + weights.high
    local function level(): SwarmTypes.SwarmLevel
        local roll = random.integer(1, total)
        if roll <= weights.off then
            return "off"
        elseif roll <= weights.off + weights.low then
            return "low"
        elseif roll <= weights.off + weights.low + weights.mid then
            return "mid"
        end
        return "high"
    end
    -- One statement per draw, so the order of the draws is the order of these lines.
    local swarm: SwarmTypes.Swarm = {
        error = "off",
        committedError = "off",
        lateCommit = "off",
        delay = "off",
        freeze = "off",
        crash = "off",
        cache = "off",
        messageLoss = "off",
        rerunTransform = "off",
        clockJump = "off",
    }
    swarm.error = level()
    swarm.committedError = level()
    swarm.lateCommit = level()
    swarm.delay = level()
    swarm.freeze = level()
    swarm.crash = level()
    swarm.cache = level()
    swarm.messageLoss = level()
    swarm.rerunTransform = level()
    swarm.clockJump = level()
    return swarm
end

return drawSwarm
