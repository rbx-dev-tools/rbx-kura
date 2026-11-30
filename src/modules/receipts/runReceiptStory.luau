-- One seeded story of purchases against the receipts module, on two servers over one store, for
-- the specs: the bench scenarios of T5 in small, until the core adapter runs the real ones.
--
-- Players buy, the platform misses half the answers and replays, saves fail, land and raise, or
-- find another owner, players change server with or without a last save, and a server closes.
-- The rules are checked after every step and at rest:
--
--   T5  a purchase answered PurchaseGranted is in the key, from that answer on;
--   E2  the key never holds the grant of a purchase twice;
--   T5  at rest, once every receipt was replayed on a healthy server, every purchase is granted.
--
-- Returns the breaches, each with the step it was seen at. The same seed gives the same story.
local ReceiptTypes = require("./ReceiptTypes")
local createHostDouble = require("./createHostDouble")
local createReceipts = require("./createReceipts")

local PRODUCT = 501
local COINS = 100
local PLAYERS = { 1234567890, 2345678901, 3456789012 }
local OUTCOMES: { createHostDouble.Scripted } = {
    "Saved",
    "Saved",
    "Saved",
    "Saved",
    "Saved",
    "SavedThenRaised",
    "SavedThenRaised",
    "Unknown",
    "Failed",
    "NotOwned",
}

type Server = { double: createHostDouble.HostDouble, receipts: ReceiptTypes.Receipts }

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

    local store: createHostDouble.Store = {}
    local breaches: { string } = {}
    local step = 0
    local servers: { Server } = {}
    local generation = 0

    local function boot(): Server
        generation += 1
        local double = createHostDouble(store, `job{generation}`)
        local receipts = createReceipts(double.host)
        receipts.handle(
            PRODUCT,
            double.grantCoins,
            function(receipt: ReceiptTypes.ReceiptInfo): createHostDouble.GrantArgs
                return { purchaseId = receipt.PurchaseId, coins = COINS }
            end
        )
        return { double = double, receipts = receipts }
    end
    servers[1], servers[2] = boot(), boot()

    -- Where the platform believes each player is, and the receipts it still owes them.
    local where: { [number]: number } = {}
    local owed: { [number]: { string } } = {}
    local purchases: { [string]: number } = {}
    local acknowledged: { [string]: boolean } = {}
    local bought = 0

    local function stored(userId: number, purchaseId: string): number
        local record = store[userId]
        return if record ~= nil then record.wallet.grants[purchaseId] or 0 else 0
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

    local function deliver(userId: number, purchaseId: string, answerLoss: number)
        local server = servers[where[userId]]
        if server == nil then
            return
        end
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
        servers[index].double.load(userId)
        replay(userId, 0.5)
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
        if server.double.wallet(userId) == nil then
            -- The session ended (another owner): the player is sent away and comes back somewhere.
            join(userId, pick(2))
        elseif roll < 0.35 then
            bought += 1
            local purchaseId = `receipt{bought}`
            purchases[purchaseId] = userId
            table.insert(owed[userId], purchaseId)
            server.double.script(OUTCOMES[pick(#OUTCOMES)])
            deliver(userId, purchaseId, 0.5)
        elseif roll < 0.55 then
            server.double.script(OUTCOMES[pick(#OUTCOMES)])
            replay(userId, 0.5)
        elseif roll < 0.7 then
            server.double.script(OUTCOMES[pick(#OUTCOMES)])
            server.double.host.saveAsync(userId)
        elseif roll < 0.9 then
            -- A change of server: with a last save, without one (a crash), or without the old
            -- server noticing, which leaves it a session the key no longer names.
            local way = random()
            if way < 0.4 then
                server.double.host.saveAsync(userId)
                server.double.lose(userId)
            elseif way < 0.7 then
                server.double.lose(userId)
            end
            join(userId, 3 - where[userId])
        else
            -- The server closes: its saves go on, its shop does not, and a new server takes its place.
            local closed = where[userId]
            server.double.close()
            replay(userId, 0.5)
            for _, other in PLAYERS do
                if where[other] == closed then
                    server.double.host.saveAsync(other)
                    server.double.lose(other)
                end
            end
            servers[closed] = boot()
            for _, other in PLAYERS do
                if where[other] == closed then
                    join(other, closed)
                end
            end
        end
        check()
    end

    -- Rest: every player on one healthy server, every receipt replayed until it is heard.
    step = steps + 1
    local last = boot()
    servers[1] = last
    for _, userId in PLAYERS do
        where[userId] = 1
        last.double.load(userId)
        replay(userId, 0)
        last.double.host.saveAsync(userId)
    end
    check()
    for purchaseId, userId in purchases do
        if stored(userId, purchaseId) ~= 1 then
            table.insert(breaches, `T5 at rest: {purchaseId} is granted {stored(userId, purchaseId)} times in the key`)
        end
    end
    for _, userId in PLAYERS do
        local record = store[userId]
        local count = 0
        for _ in record.wallet.grants do
            count += 1
        end
        if record.wallet.coins ~= count * COINS then
            table.insert(breaches, `CHECK at rest: {record.wallet.coins} coins for {count} purchases`)
        end
        if #owed[userId] > 0 then
            table.insert(breaches, `T5 at rest: {#owed[userId]} receipts were never acknowledged`)
        end
    end
    return breaches
end

return runReceiptStory
