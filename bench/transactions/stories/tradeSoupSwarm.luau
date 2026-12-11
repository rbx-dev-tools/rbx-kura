local DataStoreTypes = require("../../fakes/DataStoreTypes")
local SimTypes = require("../../sim/SimTypes")
local SwarmFormat = require("../../scenarios/SwarmFormat")
local SwarmTypes = require("../../scenarios/SwarmTypes")
local TradeTypes = require("../TradeTypes")
local WorldTypes = require("../../sim/WorldTypes")
local addSwarmFaults = require("../../scenarios/addSwarmFaults")
local atLevel = require("../../scenarios/atLevel")
local drawSwarm = require("../../scenarios/drawSwarm")
local runTradeSoup = require("../runTradeSoup")
local startClockJumps = require("../../scenarios/startClockJumps")

local scenario: TradeTypes.Scenario = {
    name = "tradeSoupSwarm",
    summary = "The trade soup, where each seed turns each kind of fault off or on at one of three "
        .. "levels (errors, committed errors, late commits, delays, transforms run twice, freezes, "
        .. "crashes, cache lifetime, clock jumps): combinations no story aims at.",
    proves = { "T2", "T1", "I1", "E2", "P1", "T6" },
    patterns = {},
    run = function(stage)
        local world = stage.world
        local swarm = drawSwarm(stage.random)
        addSwarmFaults(world, swarm)
        startClockJumps(
            world,
            stage.random,
            atLevel(SwarmFormat.CLOCK_JUMPS, swarm.clockJump),
            3,
            function(slot: number): WorldTypes.Server?
                local node = stage.nodes[slot]
                return if node ~= nil then node.server else nil
            end
        )
        -- The kinds a step of the soup may inject: those of the swarm that are on.
        local kinds: { DataStoreTypes.FaultKind } = {}
        local function allow(kind: DataStoreTypes.FaultKind, level: SwarmTypes.SwarmLevel)
            if level ~= "off" then
                table.insert(kinds, kind)
            end
        end
        allow("error", swarm.error)
        allow("committedError", swarm.committedError)
        allow("lateCommit", swarm.lateCommit)
        allow("delay", swarm.delay)
        runTradeSoup(stage, {
            freezes = atLevel(SwarmFormat.TRADE_FREEZES, swarm.freeze),
            crashes = atLevel(SwarmFormat.TRADE_CRASHES, swarm.crash),
            pickFault = function(random: SimTypes.Prng): DataStoreTypes.FaultRule?
                if #kinds == 0 then
                    return nil
                end
                local kind: DataStoreTypes.FaultKind = kinds[random.integer(1, #kinds)]
                local rule: DataStoreTypes.FaultRule = { kind = kind }
                if kind == "delay" then
                    rule.seconds = atLevel(SwarmFormat.DELAY_SECONDS, swarm.delay)
                end
                return rule
            end,
        })
    end,
}

return scenario
