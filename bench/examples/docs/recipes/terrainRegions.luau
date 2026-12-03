-- Recipes page: the terrain of a world as Kura records, one per region, and the blocks a player
-- mines or places committed with the items they give or take in one trade (the pattern the
-- bench's `miningCommit` proves over 40 seeds).
local DocsTypes = require("../DocsTypes")
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

return function(Kura: DocsTypes.Library)
    --- page
    --- piece stores
    -- 4 bytes a cell: the id of its block, 0 for air. A block mined becomes the item of that id.
    type Region = { blocks: string }
    type Bag = { items: { [string]: boolean } }

    local CELLS = 4096

    local players = Kura.createStore({ storeName = "players" })
    local worlds = Kura.createStore({ storeName = "worlds" }) -- settings, chests, the list of regions
    local regions = Kura.createStore({ storeName = "regions", renewSeconds = 30 })
    -- One module over the three stores, created before any record is loaded.
    local transactions = Transactions.create(players, { instances = { worlds, regions } })

    local region = regions.slice<<Region>>({
        key = "region",
        default = { blocks = string.rep("\0", CELLS * 4) },
        -- Stored as a buffer: base64, or zstd then base64 when that is shorter.
        serializer = Kura.serializers.record({ blocks = "" }, { blocks = Kura.serializers.bytes }),
        -- Every write rewrites the whole record, about 6 a minute for a region mined with a commit
        -- every 30 s: 600 KB keeps it under the 4 MB a key may take a minute. A change past it is
        -- refused with "TooLarge", and the commit that carries it changes nothing.
        maxBytes = 600000,
    })
    local bag = players.slice<<Bag>>({
        key = "bag",
        default = { items = {} },
        valuables = {
            items = function(data: Bag): { [string]: boolean }
                return data.items
            end,
        },
    })

    -- The server loads a region when a player comes near it ("w123-r12"), with no player of its
    -- own, and releases it when nobody is near. Yields.
    local function openRegion(regionId: string): boolean
        return regions.loadAsync(regionId).ok
    end
    --- end piece

    --- piece mine
    type Change = { cell: number, from: number, to: number }
    type Pending = typeof(transactions.transact({})) -- what a trade returns
    -- What changed in a region since its last commit: in no record yet, so no save holds it.
    type Batch = {
        changes: { [number]: Change },
        gains: { [number]: { [string]: boolean } },
        spends: { [number]: { [string]: boolean } },
        commit: Pending?,
    }
    local batches: { [string]: Batch } = {}

    local function blockOf(blocks: string, cell: number): number
        return tonumber((string.unpack("<I4", blocks, cell * 4 + 1))) or 0
    end

    local setBlocks = region.operation({
        name = "Region.set",
        run = function(data, changes: { Change }): (Region?, string?)
            local blocks = data.blocks
            for _, change in changes do
                if blockOf(blocks, change.cell) ~= change.from then
                    return nil, "Changed"
                end
                local at = change.cell * 4
                blocks = string.sub(blocks, 1, at) .. string.pack("<I4", change.to) .. string.sub(blocks, at + 5)
            end
            return { blocks = blocks }, nil
        end,
    })
    local gain = bag.operation({
        name = "Bag.gain",
        run = function(data, items: { [string]: boolean }): (Bag?, string?)
            for item in items do
                if data.items[item] then
                    return nil, "Already"
                end
                data.items[item] = true
            end
            return data, nil
        end,
    })
    local spend = bag.operation({
        name = "Bag.spend",
        run = function(data, items: { [string]: boolean }): (Bag?, string?)
            for item in items do
                if not data.items[item] then
                    return nil, "NotThere"
                end
                data.items[item] = nil
            end
            return data, nil
        end,
    })

    -- The batch of a region, nil while its commit is on its way (about a second: try again).
    local function batchOf(regionId: string): Batch?
        local batch: Batch = batches[regionId] or { changes = {}, gains = {}, spends = {}, commit = nil }
        batches[regionId] = batch
        return if batch.commit == nil then batch else nil
    end

    -- The block the players see: the batch over the record.
    local function blockAt(regionId: string, cell: number): number?
        local held = regions.read(regionId, region)
        local change = batches[regionId] and batches[regionId].changes[cell]
        return if change ~= nil then change.to elseif held ~= nil then blockOf(held.blocks, cell) else nil
    end

    -- Mining: the block leaves the terrain and its item shows in the inventory, both only in the
    -- batch. Placing: the same in reverse, with an item of the record. Never yield.
    local function mine(userId: number, regionId: string, cell: number): boolean
        local block, batch = blockAt(regionId, cell), batchOf(regionId)
        if block == nil or block == 0 or batch == nil then
            return false
        end
        local change = batch.changes[cell]
        batch.changes[cell] = { cell = cell, from = if change ~= nil then change.from else block, to = 0 }
        batch.gains[userId] = batch.gains[userId] or {}
        batch.gains[userId][tostring(block)] = true
        return true
    end

    local function place(userId: number, regionId: string, cell: number, item: string): boolean
        local held, batch = players.read(userId, bag), batchOf(regionId)
        if blockAt(regionId, cell) ~= 0 or batch == nil or held == nil or not held.items[item] then
            return false
        end
        for _, other in batches do
            if other.spends[userId] and other.spends[userId][item] then
                return false -- placed already, not committed yet
            end
        end
        local change = batch.changes[cell]
        batch.changes[cell] = { cell = cell, from = if change ~= nil then change.from else 0, to = tonumber(item) or 0 }
        batch.spends[userId] = batch.spends[userId] or {}
        batch.spends[userId][item] = true
        return true
    end

    -- Every few seconds, and before any use of a mined item: the blocks and the items in ONE
    -- trade, all or nothing. At most three players a batch (four records a trade). Never yields.
    local function commit(regionId: string): Pending?
        local batch = batches[regionId]
        if batch == nil or batch.commit ~= nil then
            return if batch ~= nil then batch.commit else nil
        end
        local changes: { Change } = {}
        for _, change in batch.changes do
            table.insert(changes, change)
        end
        local steps = { transactions.step(regionId, setBlocks, changes) }
        for userId, items in batch.spends do
            table.insert(steps, transactions.step(userId, spend, items))
        end
        for userId, items in batch.gains do
            table.insert(steps, transactions.step(userId, gain, items))
        end
        local pending = transactions.transact(steps)
        batch.commit = pending
        -- Done or failed, the records now say it all: done, they hold the change; failed, the
        -- block is back in the terrain and the item never existed.
        pending.settled(function()
            batches[regionId] = nil
        end)
        return pending
    end
    --- end piece

    --- piece use
    -- Crafting, giving, dropping or putting in a chest an item mined since the last commit: the
    -- commit first, then the use, on the record. Yields.
    local function useAsync(userId: number, regionId: string, item: string, use: () -> boolean): boolean
        local batch = batches[regionId]
        local mined = batch ~= nil and batch.gains[userId] ~= nil and batch.gains[userId][item] == true
        if mined then
            local pending = commit(regionId)
            if pending == nil or not pending.awaitAsync().ok then
                return false
            end
        end
        return use()
    end
    --- end piece
    --- end

    return {
        players = players,
        worlds = worlds,
        regions = regions,
        transactions = transactions,
        region = region,
        bag = bag,
        gain = gain,
        spend = spend,
        setBlocks = setBlocks,
        openRegion = openRegion,
        blockAt = blockAt,
        mine = mine,
        place = place,
        commit = commit,
        useAsync = useAsync,
    }
end
