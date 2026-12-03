-- One simulated server of the mining scenario: its three stores over the bench's fake data
-- stores, their latency and their injected faults, one write window for the three as a live
-- server shares it, and the game of the library on top.
local MiningTypes = require("./MiningTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local WorldTypes = require("../sim/WorldTypes")
local createLedgerGame = require("./createLedgerGame")
local createMiningKit = require("./createMiningKit")
local createNaiveGame = require("./createNaiveGame")
local createNodeServices = require("../transfers/createNodeServices")
local createTradeQueue = require("./createTradeQueue")

local function createMiningNode(
    world: WorldTypes.World,
    name: string,
    library: MiningTypes.Library,
    renewals: MiningTypes.Renewals,
    counters: { [string]: number }
): MiningTypes.Node
    local server = world.addServer(name)
    local warnings: { string } = {}
    local window: ServiceTypes.WriteWindow = { sent = {}, pausedUntil = 0 }
    local kit = createMiningKit(function(): ServiceTypes.Services
        local services = createNodeServices(server, world, counters, warnings)
        services.writes = window
        return services
    end, renewals, counters)
    local queue = createTradeQueue(function(seconds: number)
        server.sleep(seconds)
    end)
    local game = if library == "ours"
        then createLedgerGame(kit, queue, function(fn: () -> ())
            server.spawn(fn)
        end)
        else createNaiveGame(kit, queue)
    return {
        name = name,
        server = server,
        kit = kit,
        game = game,
        library = library,
        players = {},
        regions = {},
        loading = {},
        world = nil,
        positions = {},
    }
end

return createMiningNode
