-- One action of one player on a server, drawn from the seed: mine a cell of a region near them
-- (and, often, use the item at once: craft it, give it, put it in the chest, drop it), place an
-- item, take one from the world, move to the next region, or leave for a while. Uses run in a
-- thread of the server, as a game runs them, so the story never waits for a trade.
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")

local USES: { MiningTypes.Use } = { "craft", "give", "chest", "drop" }

local function count(stage: MiningTypes.Stage, name: string)
    stage.counters[name] = (stage.counters[name] or 0) + 1
end

-- Another player of the server, or nil.
local function otherOf(node: MiningTypes.Node, userId: number, random: MiningTypes.Prng): number?
    local others: { number } = {}
    for id in node.players do
        if id ~= userId then
            table.insert(others, id)
        end
    end
    table.sort(others)
    return if #others > 0 then others[random.integer(1, #others)] else nil
end

local function useSoon(
    stage: MiningTypes.Stage,
    node: MiningTypes.Node,
    userId: number,
    item: string,
    use: MiningTypes.Use
)
    local other = if use == "give" then otherOf(node, userId, stage.random) else nil
    node.server.spawn(function()
        local done = node.game.use(userId, item, use, other)
        count(stage, if done then `act.use.{use}` else `act.use.{use}.refused`)
    end)
end

-- A cell of a region near the player, as an id and a cell; nil when none is held.
local function spotNear(node: MiningTypes.Node, userId: number, random: MiningTypes.Prng): (string?, number)
    local position = node.positions[userId] or 1
    local index = math.min(position + random.integer(0, MiningFormat.NEAR - 1), MiningFormat.REGION_COUNT)
    local regionId = `{MiningFormat.WORLD}-r{index}`
    local cell = random.integer(0, MiningFormat.CELLS - 1)
    return if node.regions[regionId] ~= nil then regionId else nil, cell
end

local function actMining(stage: MiningTypes.Stage, node: MiningTypes.Node, userId: number, away: { [number]: number })
    local random = stage.random
    local game = node.game
    local roll = random.next()
    if roll < 0.5 then
        local regionId, cell = spotNear(node, userId, random)
        local block = if regionId ~= nil then game.blockAt(regionId, cell) else nil
        if regionId ~= nil and block ~= nil and block ~= 0 and game.mine(userId, regionId, cell) then
            count(stage, "act.mine")
            if random.chance(0.4) then
                useSoon(stage, node, userId, tostring(block), USES[random.integer(1, #USES)])
            end
        end
    elseif roll < 0.65 then
        local regionId, cell = spotNear(node, userId, random)
        local items = game.inventory(userId)
        if regionId ~= nil and #items > 0 then
            local item = items[random.integer(1, #items)]
            if game.place(userId, regionId, cell, item) then
                count(stage, "act.place")
            end
        end
    elseif roll < 0.8 then
        local items = game.inventory(userId)
        if #items > 0 then
            useSoon(stage, node, userId, items[random.integer(1, #items)], USES[random.integer(1, #USES)])
        end
    elseif roll < 0.86 then
        local kit = node.kit
        local world: { string } = {}
        local function collect(held: MiningTypes.Items?)
            if held ~= nil then
                for _, set in { held.blocks, held.tools } do
                    for item in set do
                        table.insert(world, item)
                    end
                end
            end
        end
        collect(kit.worlds.read(MiningFormat.WORLD, kit.chest))
        collect(kit.worlds.read(MiningFormat.WORLD, kit.ground))
        table.sort(world)
        if #world > 0 then
            useSoon(stage, node, userId, world[random.integer(1, #world)], "take")
        end
    elseif roll < 0.97 then
        local position = (node.positions[userId] or 1) + (if random.chance(0.5) then 1 else -1)
        node.positions[userId] = math.clamp(position, 1, MiningFormat.REGION_COUNT)
        count(stage, "act.move")
        stage.sync(node)
    else
        count(stage, "act.away")
        stage.leave(node, userId)
        away[userId] = stage.world.scheduler.now() + random.range(3, 15)
        stage.sync(node)
    end
end

return actMining
