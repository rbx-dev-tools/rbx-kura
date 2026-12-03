-- The three stores of one server of the mining scenario, as the recipe lays them out
-- (`docs/guides/recipes.md`, "Terrain as records"): `players` (renewal 10 s), `worlds` (its
-- chest and its ground, 10 s) and `regions` (one record per region, its blocks as bytes, 30 s),
-- one write window for the three, and the transactions module over all of them. Every member is
-- a call of the public API.
local KuraTypes = require("../../src/KuraTypes")
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local cellBlock = require("./cellBlock")
local createStore = require("../../src/core/store/createStore")
local createTransactions = require("../../modules/transactions/createTransactions")
local declareItemMoves = require("./declareItemMoves")
local serializers = require("../../src/serializers/serializers")
local withCell = require("./withCell")

type Items = MiningTypes.Items
type Region = MiningTypes.Region
type Change = MiningTypes.Change

local function itemsSlice(store: KuraTypes.Store, key: string): KuraTypes.Slice<Items>
    return store.slice<<Items>>({
        key = key,
        default = { blocks = {}, tools = {} },
        valuables = {
            blocks = function(data: Items): { [string]: boolean }
                return data.blocks
            end,
            tools = function(data: Items): { [string]: boolean }
                return data.tools
            end,
        },
    })
end

local function createMiningKit(
    services: () -> ServiceTypes.Services,
    renewals: MiningTypes.Renewals,
    counters: { [string]: number }
): MiningTypes.Kit
    local function open(storeName: string, renewSeconds: number): KuraTypes.Store
        return createStore({
            services = services(),
            storeName = storeName,
            renewSeconds = renewSeconds,
            freezeValues = true,
            strictUpdates = true,
        })
    end
    local players = open(MiningFormat.PLAYERS, renewals.players)
    local worlds = open(MiningFormat.WORLDS, renewals.worlds)
    local regions = open(MiningFormat.REGIONS, renewals.regions)
    local transactions = createTransactions(players, { instances = { worlds, regions } })

    local bag = itemsSlice(players, "bag")
    local chest = itemsSlice(worlds, "chest")
    local ground = itemsSlice(worlds, "ground")
    local region = regions.slice<<Region>>({
        key = "region",
        -- Empty until the region is generated, at its first load.
        default = { blocks = "" },
        serializer = serializers.record({ blocks = "" }, { blocks = serializers.bytes }),
        maxBytes = 1000000,
    })

    local setBlocks = region.operation({
        name = "Region.set",
        run = function(data, changes: { Change }): (Region?, string?)
            local blocks = data.blocks
            for _, change in changes do
                if cellBlock(blocks, change.cell) ~= change.from then
                    return nil, "Changed"
                end
                blocks = withCell(blocks, change.cell, change.to)
            end
            return { blocks = blocks }, nil
        end,
    })
    -- What the server that loads a region first writes into it, the same on every server.
    local generate = region.operation({
        name = "Region.generate",
        run = function(data, blocks: string): (Region?, string?)
            if data.blocks ~= "" then
                return nil, "Generated"
            end
            return { blocks = blocks }, nil
        end,
    })
    local gain, spend = declareItemMoves(bag, "Bag")
    local store, unstore = declareItemMoves(chest, "Chest")
    local drop, pick = declareItemMoves(ground, "Ground")
    local craft = bag.operation({
        name = "Bag.craft",
        run = function(data, id: string): (Items?, string?)
            if not data.blocks[id] then
                return nil, "NotThere"
            end
            data.blocks[id] = nil
            data.tools[id] = true
            return data, nil
        end,
    })

    return {
        players = players,
        worlds = worlds,
        regions = regions,
        bag = bag,
        chest = chest,
        ground = ground,
        region = region,
        setBlocks = setBlocks,
        generate = generate,
        gain = gain,
        spend = spend,
        craft = craft,
        store = store,
        unstore = unstore,
        drop = drop,
        pick = pick,
        transactions = transactions,
        counters = counters,
    }
end

return createMiningKit
