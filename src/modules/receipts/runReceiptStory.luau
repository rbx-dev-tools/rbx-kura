-- One seeded story of purchases against the receipts module on the real core, on two servers of
-- one simulated experience, for the specs: the bench scenarios of T5 in small.
--
-- Players buy, the platform misses half the answers and replays, saves fail before or after they
-- land, players change server with a release, with a crash, or without the old server noticing,
-- and a server closes. The rules are checked after every step and at rest:
--
--   T5  a purchase answered PurchaseGranted is in the key, from that answer on;
--   E2  the key never holds the grant of a purchase twice;
--   T5  at rest, once every receipt was replayed on a healthy server, every purchase is granted.
--
-- Returns the breaches, each with the step it was seen at. The same seed gives the same story.
local ReceiptTypes = require("./ReceiptTypes")
local TestingTypes = require("../../testing/TestingTypes")
local createReceiptBench = require("./createReceiptBench")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local PRODUCT = 501
local COINS = 100
local PLAYERS = { 1234567890, 2345678901, 3456789012 }
-- What the next write of the buyer's key does: nothing special, lands and raises, or fails.
local FAULTS: { TestingTypes.StoryFault } =
    { "none", "none", "none", "none", "none", "after", "after", "before", "before" }

local function runReceiptStory(seed: number, steps: number): { string }
    -- Park and Miller's generator: every product stays far below 2^53.
    local state = seed % 2147483646 + 1
    local function random(): number
        state = (state * 48271) % 2147483647
        return state / 2147483647
    end
    local function pick(count: number): number
        return math.min(count, math.floor(random() * count) + 1)
    end

    local bench = createReceiptBench()
    local world = bench.world
    local breaches: { string } = {}
    local step = 0
    local servers: { TestingTypes.ReceiptBenchServer } = {}
    local generation = 0

    local function boot(): TestingTypes.ReceiptBenchServer
        generation += 1
        local server = bench.server(`job{generation}`)
        server.receipts.handle(
            PRODUCT,
            server.grantCoins,
            function(receipt: ReceiptTypes.ReceiptInfo): TestingTypes.ReceiptGrantArgs
                return { purchaseId = receipt.PurchaseId, coins = COINS }
            end
        )
        return server
    end
    servers[1], servers[2] = boot(), boot()

    -- Where the platform believes each player is, and the receipts it still owes them.
    local where: { [number]: number } = {}
    local owed: { [number]: { string } } = {}
    local purchases: { [string]: number } = {}
    local acknowledged: { [string]: boolean } = {}
    local bought = 0

    local function stored(userId: number, purchaseId: string): number
        local wallet = bench.stored(userId)
        return if wallet ~= nil then wallet.grants[purchaseId] or 0 else 0
    end

    local function check()
        for purchaseId, userId in purchases do
            local count = stored(userId, purchaseId)
            if count > 1 then
                table.insert(breaches, `E2 step {step}: {purchaseId} is granted {count} times in the key`)
            end
            if acknowledged[purchaseId] and count ~= 1 then
                table.insert(breaches, `T5 step {step}: {purchaseId} was acknowledged and the key holds {count}`)
            end
        end
    end

    local function fault(userId: number)
        local when: TestingTypes.StoryFault = FAULTS[pick(#FAULTS)]
        if when == "after" then
            world.failNext("UpdateAsync", bench.keyOf(userId), "after")
        elseif when == "before" then
            world.failNext("UpdateAsync", bench.keyOf(userId), "before")
        elseif when == "none" then
            -- The write goes through untouched.
        else
            exhaustiveMatch(when)
        end
    end

    local function deliver(userId: number, purchaseId: string, answerLoss: number)
        local server = servers[where[userId]]
        if
            server.receipts.process({ PurchaseId = purchaseId, PlayerId = userId, ProductId = PRODUCT })
            == "PurchaseGranted"
        then
            acknowledged[purchaseId] = true
            if random() >= answerLoss then
                local list = owed[userId]
                local index = table.find(list, purchaseId)
                if index ~= nil then
                    table.remove(list, index)
                end
            end
        end
    end

    local function replay(userId: number, answerLoss: number)
        for _, purchaseId in table.clone(owed[userId]) do
            deliver(userId, purchaseId, answerLoss)
        end
    end

    local function join(userId: number, index: number)
        where[userId] = index
        if servers[index].load(userId) then
            replay(userId, 0.5)
        end
    end

    for _, userId in PLAYERS do
        owed[userId] = {}
        join(userId, pick(2))
    end

    for index = 1, steps do
        step = index
        local userId = PLAYERS[pick(#PLAYERS)]
        local server = servers[where[userId]]
        local roll = random()
        if server.wallet(userId) == nil then
            -- The session ended, or the load failed: the player comes back somewhere.
            join(userId, pick(2))
        elseif roll < 0.35 then
            bought += 1
            local purchaseId = `receipt{bought}`
            purchases[purchaseId] = userId
            table.insert(owed[userId], purchaseId)
            fault(userId)
            deliver(userId, purchaseId, 0.5)
        elseif roll < 0.55 then
            fault(userId)
            replay(userId, 0.5)
        elseif roll < 0.7 then
            fault(userId)
            server.playerData.saveAsync(userId)
        elseif roll < 0.9 then
            -- A change of server: with a release, with a crash-like silence the new server has to
            -- wait out, or without the old server noticing until it wakes with a dead lease.
            local way = random()
            if way < 0.5 then
                server.leave(userId)
                join(userId, 3 - where[userId])
            else
                world.freeze(server.job)
                join(userId, 3 - where[userId])
                world.thaw(server.job)
            end
        else
            -- The server closes: its releases go, its shop does not, and a new server takes its place.
            local closed = where[userId]
            world.close(server.job)
            replay(userId, 0.5)
            world.advance(30)
            world.stop(server.job)
            servers[closed] = boot()
            for _, other in PLAYERS do
                if where[other] == closed then
                    join(other, closed)
                end
            end
        end
        world.advance(random() * 3)
        check()
    end

    -- Rest: the two servers close, and one healthy server hears every receipt until it answers.
    step = steps + 1
    for _, server in servers do
        world.close(server.job)
    end
    world.advance(30)
    for _, server in servers do
        world.stop(server.job)
    end
    local last = boot()
    servers[1] = last
    for _, userId in PLAYERS do
        where[userId] = 1
        if not last.load(userId) then
            table.insert(breaches, `CHECK at rest: the record of {userId} could not be loaded`)
        end
        for _ = 1, 5 do
            replay(userId, 0)
            world.advance(2)
        end
        last.playerData.saveAsync(userId)
    end
    check()
    for purchaseId, userId in purchases do
        if stored(userId, purchaseId) ~= 1 then
            table.insert(breaches, `T5 at rest: {purchaseId} is granted {stored(userId, purchaseId)} times in the key`)
        end
    end
    for _, userId in PLAYERS do
        local wallet = bench.stored(userId)
        local count = 0
        if wallet ~= nil then
            for _ in wallet.grants do
                count += 1
            end
        end
        if wallet == nil or wallet.coins ~= count * COINS then
            table.insert(breaches, `CHECK at rest: {if wallet then wallet.coins else 0} coins for {count} purchases`)
        end
        if #owed[userId] > 0 then
            table.insert(breaches, `T5 at rest: {#owed[userId]} receipts were never acknowledged`)
        end
    end
    for _, failure in world.failures do
        table.insert(breaches, `CHECK: a thread threw: {failure}`)
    end
    return breaches
end

return runReceiptStory
