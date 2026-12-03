-- The stage of the mining scenario: its servers, and what the story does on them. Every load and
-- release runs in a thread of its server, as a game runs them; the story only starts them.
local KuraTypes = require("../../src/KuraTypes")
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")
local createMiningNode = require("./createMiningNode")
local initialBlocks = require("./initialBlocks")
local regionIdOf = require("./regionIdOf")

type Node = MiningTypes.Node

local function createMiningStage(
    world: WorldTypes.World,
    library: MiningTypes.Library,
    renewals: MiningTypes.Renewals
): MiningTypes.Stage
    local nodes: { Node } = {}
    local counters: { [string]: number } = {}

    local function running(node: Node): boolean
        return node.server.status() == "running"
    end

    local function count(name: string)
        counters[name] = (counters[name] or 0) + 1
    end

    -- Loads a region and generates its terrain the first time it is loaded. Yields.
    local function openRegion(node: Node, index: number)
        local regionId = regionIdOf(index)
        local kit = node.kit
        local loaded = kit.regions.loadAsync(regionId)
        node.loading[regionId] = nil
        if not loaded.ok then
            count(`region.load.{loaded.reason}`)
            return
        end
        count("region.loaded")
        node.regions[regionId] = loaded.value
        local held = kit.regions.read(regionId, kit.region)
        if held ~= nil and held.blocks == "" then
            kit.regions.apply(regionId, kit.generate, (initialBlocks(index)))
        end
    end

    -- Commits what the game holds of a record, then releases it. Yields.
    local function release(node: Node, name: string, id: number | string, session: KuraTypes.Session)
        node.loading[name] = true
        node.game.beforeRelease(id)
        local kit = node.kit
        local store = if type(id) == "number"
            then kit.players
            elseif id == MiningFormat.WORLD then kit.worlds
            else kit.regions
        store.releaseAsync(session)
        node.loading[name] = nil
    end

    local stage: MiningTypes.Stage
    stage = {
        world = world,
        random = world.scenarioRandom,
        library = library,
        nodes = nodes,
        counters = counters,
        renewals = renewals,
        node = function(name: string): Node
            local node = createMiningNode(world, name, library, renewals, counters)
            table.insert(nodes, node)
            return node
        end,
        sleep = world.sleep,
        running = running,
        join = function(node: Node, userId: number)
            local name = `u{userId}`
            if not running(node) or node.players[userId] ~= nil or node.loading[name] then
                return
            end
            node.loading[name] = true
            node.server.playerJoined(userId)
            node.server.spawn(function()
                local loaded = node.kit.players.loadAsync(userId)
                node.loading[name] = nil
                if loaded.ok then
                    node.players[userId] = loaded.value
                else
                    count(`player.load.{loaded.reason}`)
                end
            end)
        end,
        leave = function(node: Node, userId: number)
            local session = node.players[userId]
            node.players[userId] = nil
            node.positions[userId] = nil
            if not running(node) or session == nil then
                return
            end
            node.server.playerLeft(userId)
            node.server.spawn(function()
                release(node, `u{userId}`, userId, session)
            end)
        end,
        holdWorld = function(node: Node)
            if not running(node) or node.world ~= nil or node.loading[MiningFormat.WORLD] then
                return
            end
            node.loading[MiningFormat.WORLD] = true
            node.server.spawn(function()
                local loaded = node.kit.worlds.loadAsync(MiningFormat.WORLD)
                node.loading[MiningFormat.WORLD] = nil
                if loaded.ok then
                    node.world = loaded.value
                end
            end)
        end,
        freeWorld = function(node: Node)
            local session = node.world
            node.world = nil
            if running(node) and session ~= nil then
                node.server.spawn(function()
                    release(node, MiningFormat.WORLD, MiningFormat.WORLD, session)
                end)
            end
        end,
        sync = function(node: Node)
            if not running(node) then
                return
            end
            local wanted: { [string]: number } = {}
            for userId, position in node.positions do
                if node.players[userId] ~= nil then
                    for index = position, math.min(position + MiningFormat.NEAR - 1, MiningFormat.REGION_COUNT) do
                        wanted[regionIdOf(index)] = index
                    end
                end
            end
            for regionId, index in wanted do
                if node.regions[regionId] == nil and not node.loading[regionId] then
                    node.loading[regionId] = true
                    node.server.spawn(openRegion, node, index)
                end
            end
            for regionId, session in table.clone(node.regions) do
                if wanted[regionId] == nil and not node.loading[regionId] then
                    node.regions[regionId] = nil
                    count("region.released")
                    node.server.spawn(release, node, regionId, regionId, session)
                end
            end
        end,
        shutdown = function(node: Node)
            if running(node) then
                world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, function()
                    node.server.shutdown()
                end)
            end
        end,
    }
    return stage
end

return createMiningStage
