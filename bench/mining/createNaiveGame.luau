-- The naive way the scenario must catch: a block mined changes the region's record and the item
-- goes into the player's record at once, two operations on two records, each saved by the
-- renewal of its own store (players every 10 s, regions every 30 s). A crash between the two
-- saves leaves the block in the region and its item with the player, or neither.
local KuraTypes = require("../../src/KuraTypes")
local MiningTypes = require("./MiningTypes")
local blocksOnly = require("./blocksOnly")
local cellBlock = require("./cellBlock")
local useItem = require("./useItem")

local function createNaiveGame(kit: MiningTypes.Kit, queue: (job: () -> ()) -> ()): MiningTypes.Game
    local function blockAt(regionId: string, cell: number): number?
        local held = kit.regions.read(regionId, kit.region)
        return if held ~= nil then cellBlock(held.blocks, cell) else nil
    end

    local function mine(userId: number, regionId: string, cell: number): boolean
        local block = blockAt(regionId, cell)
        if block == nil or block == 0 or kit.players.read(userId, kit.bag) == nil then
            return false
        end
        local item = tostring(block)
        local changed = kit.regions.apply(regionId, kit.setBlocks, { { cell = cell, from = block, to = 0 } })
        if not changed.ok then
            return false
        end
        return kit.players.apply(userId, kit.gain, blocksOnly({ [item] = true })).ok
    end

    local function place(userId: number, regionId: string, cell: number, item: string): boolean
        if blockAt(regionId, cell) ~= 0 then
            return false
        end
        if not kit.players.apply(userId, kit.spend, blocksOnly({ [item] = true })).ok then
            return false
        end
        return kit.regions.apply(regionId, kit.setBlocks, { { cell = cell, from = 0, to = tonumber(item) or 0 } }).ok
    end

    local function inventory(userId: number): { string }
        local held = kit.players.read(userId, kit.bag)
        local items: { string } = {}
        if held ~= nil then
            for _, set in { held.blocks, held.tools } do
                for item in set do
                    table.insert(items, item)
                end
            end
        end
        table.sort(items)
        return items
    end

    return {
        mine = mine,
        place = place,
        use = function(userId: number, item: string, use: MiningTypes.Use, other: number?): boolean
            return useItem(kit, queue, userId, item, use, other)
        end,
        blockAt = blockAt,
        inventory = inventory,
        commit = function(_: string?) end,
        beforeRelease = function(_: KuraTypes.Id) end,
    }
end

return createNaiveGame
