local ScenarioTypes = require("../ScenarioTypes")
local SwarmFormat = require("../SwarmFormat")
local addSwarmFaults = require("../addSwarmFaults")
local atLevel = require("../atLevel")
local drawSwarm = require("../drawSwarm")
local runSoup = require("../runSoup")
local startClockJumps = require("../startClockJumps")

local scenario: ScenarioTypes.Scenario = {
    name = "soupSwarm",
    summary = "The soup, where each seed turns each kind of fault off or on at one of three levels "
        .. "(errors, committed errors, late commits, delays, transforms run twice, freezes, crashes, "
        .. "outages, cache lifetime, lost messages, clock jumps): combinations no story aims at.",
    proves = { "P1", "P2", "T1", "I1", "E1", "E2", "E5" },
    needs = {},
    lossless = false,
    run = function(stage)
        local world = stage.world
        local swarm = drawSwarm(stage.random)
        addSwarmFaults(world, swarm)
        local names: { string } = {}
        startClockJumps(world, stage.random, atLevel(SwarmFormat.CLOCK_JUMPS, swarm.clockJump), 3, function(slot)
            return world.findServer(names[slot])
        end)
        runSoup(stage, {
            crashRolls = atLevel(SwarmFormat.SOUP_CRASH_ROLLS, swarm.crash),
            freezeRolls = atLevel(SwarmFormat.SOUP_FREEZE_ROLLS, swarm.freeze),
            outageRolls = atLevel(SwarmFormat.SOUP_OUTAGE_ROLLS, swarm.error),
        }, names)
    end,
}

return scenario
