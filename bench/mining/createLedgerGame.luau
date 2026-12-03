-- The pattern of the recipe (`docs/guides/recipes.md`, "Terrain as records"), as a game on one
-- server: a block mined or placed changes no record. The change and the item it gives or takes
-- wait in the batch of the region, held by the server only, and one trade commits the batch, the
-- region and its players, all or nothing, every COMMIT_SECONDS and before anything that needs it:
--
--   * an item mined since the last commit is used (crafted, given, put in a chest, dropped): the
--     commit first, then the use acts on the record that now holds it;
--   * a record is released (a player leaves, nobody is near a region any more): the commit first;
--   * a fourth player acts in a region: the batch is committed first (four records a trade).
--
-- Records change only by a commit, so each store's renewal, whatever its period, saves a record
-- that holds no part of a batch: a crash loses the batch whole, the block back in the terrain and
-- the item never made. While a batch commits, its changes stay in what the players see, and a
-- new batch gathers over it.
local KuraTypes = require("../../src/KuraTypes")
local MiningTypes = require("./MiningTypes")
local blocksOnly = require("./blocksOnly")
local cellBlock = require("./cellBlock")
local useItem = require("./useItem")

type Batch = MiningTypes.Batch

-- A trade holds four records at most: the region and three players.
local PLAYERS_PER_BATCH = 3

local function newBatch(): Batch
    return { changes = {}, gains = {}, spends = {} }
end

local function count(counters: { [string]: number }, name: string)
    counters[name] = (counters[name] or 0) + 1
end

local function createLedgerGame(
    kit: MiningTypes.Kit,
    queue: (job: () -> ()) -> (),
    spawn: (fn: () -> ()) -> ()
): MiningTypes.Game
    -- The batch of each region that gathers changes, and the one being committed.
    local current: { [string]: Batch } = {}
    local committing: { [string]: Batch } = {}

    local function recordBlock(regionId: string, cell: number): number?
        local held = kit.regions.read(regionId, kit.region)
        return if held ~= nil then cellBlock(held.blocks, cell) else nil
    end

    local function blockAt(regionId: string, cell: number): number?
        local recorded = recordBlock(regionId, cell)
        if recorded == nil then
            return nil
        end
        local gathering, sent = current[regionId], committing[regionId]
        local change = if gathering ~= nil then gathering.changes[cell] else nil
        if change == nil and sent ~= nil then
            change = sent.changes[cell]
        end
        return if change ~= nil then change.to else recorded
    end

    -- Whether `userId` got `item` from a batch not committed yet, and which regions hold it.
    local function minedIn(userId: number, item: string): { string }
        local found: { string } = {}
        for _, batches in { current, committing } do
            for regionId, batch in batches do
                local gains = batch.gains[userId]
                if gains ~= nil and gains[item] and not table.find(found, regionId) then
                    table.insert(found, regionId)
                end
            end
        end
        return found
    end

    local function placedIn(userId: number, item: string): boolean
        for _, batches in { current, committing } do
            for _, batch in batches do
                local spends = batch.spends[userId]
                if spends ~= nil and spends[item] then
                    return true
                end
            end
        end
        return false
    end

    local function commitRegion(regionId: string)
        queue(function()
            local batch = current[regionId]
            if batch == nil then
                return
            end
            current[regionId] = nil
            local t = kit.transactions
            local changes: { MiningTypes.Change } = {}
            for _, change in batch.changes do
                if change.from ~= change.to then
                    table.insert(changes, change)
                end
            end
            table.sort(changes, function(a: MiningTypes.Change, b: MiningTypes.Change): boolean
                return a.cell < b.cell
            end)
            local steps: { KuraTypes.OperationStep } = {}
            if #changes > 0 then
                table.insert(steps, t.step(regionId, kit.setBlocks, changes))
            end
            -- Spends first: an item placed then mined again in one batch leaves and comes back.
            for userId, items in batch.spends do
                if next(items) ~= nil then
                    table.insert(steps, t.step(userId, kit.spend, blocksOnly(items)))
                end
            end
            for userId, items in batch.gains do
                if next(items) ~= nil then
                    table.insert(steps, t.step(userId, kit.gain, blocksOnly(items)))
                end
            end
            if #steps == 0 then
                return
            end
            committing[regionId] = batch
            local result = t.transact(steps).awaitAsync()
            committing[regionId] = nil
            count(kit.counters, if result.ok then "commit.done" else `commit.{result.reason}`)
        end)
    end

    -- The batch a change of `userId` goes to, or nil when it would need a fifth record: that
    -- batch is committed now, and the player tries again.
    local function batchFor(regionId: string, userId: number): Batch?
        local batch = current[regionId] or newBatch()
        current[regionId] = batch
        if batch.gains[userId] == nil and batch.spends[userId] == nil then
            local players: { [number]: boolean } = {}
            for id in batch.gains do
                players[id] = true
            end
            for id in batch.spends do
                players[id] = true
            end
            local others = 0
            for _ in players do
                others += 1
            end
            if others >= PLAYERS_PER_BATCH then
                spawn(function()
                    commitRegion(regionId)
                end)
                return nil
            end
        end
        return batch
    end

    local function change(batch: Batch, regionId: string, cell: number, to: number)
        local before = batch.changes[cell]
        local from: number
        if before ~= nil then
            from = before.from
        else
            local committed = committing[regionId]
            local pending = if committed ~= nil then committed.changes[cell] else nil
            from = if pending ~= nil then pending.to else recordBlock(regionId, cell) or 0
        end
        batch.changes[cell] = { cell = cell, from = from, to = to }
    end

    local function mine(userId: number, regionId: string, cell: number): boolean
        local block = blockAt(regionId, cell)
        if block == nil or block == 0 or kit.players.read(userId, kit.bag) == nil then
            return false
        end
        local batch = batchFor(regionId, userId)
        if batch == nil then
            return false
        end
        change(batch, regionId, cell, 0)
        local item = tostring(block)
        local spends = batch.spends[userId]
        if spends ~= nil and spends[item] then
            spends[item] = nil -- placed and mined again by the same player: nothing moves
        else
            local gains = batch.gains[userId] or {}
            batch.gains[userId] = gains
            gains[item] = true
        end
        return true
    end

    local function place(userId: number, regionId: string, cell: number, item: string): boolean
        local held = kit.players.read(userId, kit.bag)
        if blockAt(regionId, cell) ~= 0 or held == nil then
            return false
        end
        local own = current[regionId]
        local minedHere = own ~= nil and own.gains[userId] ~= nil and own.gains[userId][item] == true
        local inRecord = held.blocks[item] == true and not placedIn(userId, item) and #minedIn(userId, item) == 0
        if not minedHere and not inRecord then
            return false
        end
        local batch = batchFor(regionId, userId)
        if batch == nil then
            return false
        end
        change(batch, regionId, cell, tonumber(item) or 0)
        if minedHere then
            batch.gains[userId][item] = nil -- mined and placed again here: nothing moves
        else
            local spends = batch.spends[userId] or {}
            batch.spends[userId] = spends
            spends[item] = true
        end
        return true
    end

    local function use(userId: number, item: string, kind: MiningTypes.Use, other: number?): boolean
        if kind ~= "take" then
            -- Mined and not committed: in no record yet. The commit first.
            for _, regionId in minedIn(userId, item) do
                commitRegion(regionId)
            end
            if #minedIn(userId, item) > 0 or placedIn(userId, item) then
                return false
            end
        end
        return useItem(kit, queue, userId, item, kind, other)
    end

    local function commit(regionId: string?)
        if regionId ~= nil then
            commitRegion(regionId)
            return
        end
        local ids: { string } = {}
        for id in current do
            table.insert(ids, id)
        end
        table.sort(ids)
        for _, id in ids do
            commitRegion(id)
        end
    end

    local function inventory(userId: number): { string }
        local held = kit.players.read(userId, kit.bag)
        local items: { string } = {}
        if held ~= nil then
            for _, set in { held.blocks, held.tools } do
                for item in set do
                    if not placedIn(userId, item) then
                        table.insert(items, item)
                    end
                end
            end
        end
        for _, batches in { current, committing } do
            for _, batch in batches do
                local gains = batch.gains[userId]
                if gains ~= nil then
                    for item in gains do
                        table.insert(items, item)
                    end
                end
            end
        end
        table.sort(items)
        return items
    end

    local function beforeRelease(id: KuraTypes.Id)
        if type(id) == "string" then
            commitRegion(id)
            return
        end
        for regionId, batch in current do
            if batch.gains[id] ~= nil or batch.spends[id] ~= nil then
                commitRegion(regionId)
            end
        end
    end

    return {
        mine = mine,
        place = place,
        use = use,
        blockAt = blockAt,
        inventory = inventory,
        commit = commit,
        beforeRelease = beforeRelease,
    }
end

return createLedgerGame
