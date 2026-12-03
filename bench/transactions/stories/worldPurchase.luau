-- A developer product that acts on a world (docs/modules/receipts.md, "A purchase that acts on a
-- world"): players buy an effect for a whole world, from the world's server or from a lobby. The
-- receipt only credits a voucher in the buyer's record (one store, one write, then
-- PurchaseGranted); a trade across the players' and the worlds' instances spends it on the world
-- when the server holds both, and until then it waits in the buyer's record.
--
-- Three servers: a lobby that holds players and no world, the server of the worlds, and the one
-- that takes the worlds over when that one crashes or shuts down. The lobby or the server of the
-- worlds crashes at a random write (any step of a purchase or of a spend, over the seeds), writes
-- fail or land with an Unknown answer, players go from the lobby to the worlds and back (right
-- after a purchase too), Roblox presents receipts again on whatever server the buyer is on (after
-- a crash, after a granted one too), and the server of the worlds shuts down in the middle. At the
-- end a server holds every world and every buyer, receipts not granted are presented until they
-- are, and every voucher is spent. Checked (checkPurchases): each purchase acts on its world
-- exactly once, never zero once Roblox was told PurchaseGranted, never twice.
local ShopFormat = require("../ShopFormat")
local ShopTypes = require("../ShopTypes")
local TradeTypes = require("../TradeTypes")
local aimVoucher = require("../aimVoucher")
local crashAtWrite = require("../crashAtWrite")
local presentReceipt = require("../presentReceipt")
local redeemVouchers = require("../redeemVouchers")
local troubleStores = require("../troubleStores")

local USERS = { 1001, 1002, 1003, 1004 }
local WORLDS = { "plot1", "plot2" }
local OPTIONS: TradeTypes.NodeOptions = { split = true, shop = true }

local function running(node: TradeTypes.Node?): boolean
    return node ~= nil and node.server.status() == "running"
end

local worldPurchase: TradeTypes.Scenario = {
    name = "worldPurchase",
    summary = "Players buy an effect for a whole world, on its server or from a lobby: the receipt "
        .. "credits a voucher in the buyer's record, a trade across two instances spends it on the "
        .. "world; crash at a random write, Unknown answers, players leaving mid-purchase, receipts "
        .. "presented again on another server, the world's server shutting down.",
    proves = { "T5", "T2", "T4", "E2", "P1", "T6" },
    patterns = {},
    run = function(stage)
        local random = stage.random
        local purchases = stage.shop.purchases
        local lobby = stage.node("L", OPTIONS)
        local host = stage.node("A", OPTIONS)
        local spare: TradeTypes.Node? = stage.node("B", OPTIONS)
        for _, worldId in WORLDS do
            stage.hold(host, worldId)
        end
        for _, worldId in WORLDS do
            stage.held(host, worldId, 30)
        end
        -- Where each player is, as far as the script knows.
        local where: { [number]: TradeTypes.Node } = {}
        local function place(userId: number, node: TradeTypes.Node)
            stage.join(node, userId)
            where[userId] = node
        end
        local function travel(userId: number)
            local from = where[userId]
            local to = if from == lobby and running(host) then host elseif running(lobby) then lobby else host
            if to == from then
                return
            end
            if from ~= nil and running(from) then
                stage.leave(from, userId)
            end
            place(userId, to)
        end
        for index, userId in USERS do
            place(userId, if index % 2 == 0 then lobby else host)
        end
        for _, userId in USERS do
            stage.joined(where[userId], userId, 30)
        end
        stage.sleep(random.range(11, 14))
        troubleStores(stage, { "L", "A", "B" }, random.integer(1, 4))
        local victim = if random.chance(0.5) then host else lobby
        crashAtWrite(stage, victim, random.integer(1, 30), if random.chance(0.5) then 0 else random.range(0.02, 0.5))

        -- The world is aimed and saved, then the prompt opens and Roblox presents the receipt.
        local function buy(userId: number)
            local node = where[userId]
            if not running(node) then
                return
            end
            local aimed = aimVoucher(node, userId, WORLDS[random.integer(1, #WORLDS)])
            local waited = 0
            while aimed() == nil and waited < ShopFormat.AIM_SECONDS do
                stage.sleep(0.25)
                waited += 0.25
            end
            if aimed() ~= "Saved" then
                return
            end
            local purchase: ShopTypes.Purchase = {
                receipt = {
                    PurchaseId = stage.world.nextId("purchase"),
                    PlayerId = userId,
                    ProductId = ShopFormat.PRODUCT,
                },
                granted = false,
                presented = 0,
            }
            table.insert(purchases, purchase)
            presentReceipt(node, purchase)
            if random.chance(0.2) then
                -- The buyer leaves with the purchase in flight.
                stage.sleep(random.range(0, 0.3))
                travel(userId)
            end
        end
        -- Roblox asks again, on the server the buyer is on: mostly a receipt not granted yet, now
        -- and then one already granted.
        local function presentAgain()
            local waiting: { ShopTypes.Purchase } = {}
            for _, purchase in purchases do
                if not purchase.granted or random.chance(0.15) then
                    table.insert(waiting, purchase)
                end
            end
            if #waiting > 0 then
                local purchase = waiting[random.integer(1, #waiting)]
                local node = where[purchase.receipt.PlayerId]
                if running(node) then
                    presentReceipt(node, purchase)
                end
            end
        end

        local elapsed = 0
        while elapsed < 150 do
            local wait = random.range(0.1, 2.5)
            stage.sleep(wait)
            elapsed += wait
            local nextHost = spare
            if not running(host) and nextHost ~= nil then
                -- The next server takes the worlds: it waits for the lease of a crashed holder, or
                -- gets the records released by a shutdown. The players there follow.
                local old = host
                host, spare = nextHost, nil
                for _, worldId in WORLDS do
                    stage.hold(host, worldId)
                end
                for _, userId in USERS do
                    if where[userId] == old then
                        place(userId, host)
                    end
                end
                stage.sleep(random.range(3, 8))
            elseif not running(lobby) and running(host) then
                for _, userId in USERS do
                    if where[userId] == lobby then
                        place(userId, host)
                    end
                end
                lobby = host
            else
                local roll = random.next()
                local userId = USERS[random.integer(1, #USERS)]
                if roll < 0.3 then
                    buy(userId)
                elseif roll < 0.5 then
                    presentAgain()
                elseif roll < 0.72 then
                    for _, one in USERS do
                        if where[one] == host then
                            redeemVouchers(stage, host, one)
                        end
                    end
                elseif roll < 0.86 then
                    travel(userId)
                elseif roll < 0.88 and spare ~= nil then
                    -- The server of the worlds shuts down in the middle of it all.
                    stage.shutdown(host)
                end
            end
        end

        -- Everybody comes back once: a server that holds every world and every buyer presents the
        -- receipts not granted and spends every voucher.
        for index = 1, #stage.nodes do
            local node = stage.nodes[index]
            if running(node) then
                for userId in table.clone(node.base.sessions) do
                    stage.leave(node, userId)
                end
                for _, worldId in WORLDS do
                    stage.free(node, worldId)
                end
            end
        end
        stage.sleep(20)
        for index = 1, #stage.nodes do
            stage.nodes[index].server.crash()
        end
        local final = stage.node("F", OPTIONS)
        for _, worldId in WORLDS do
            stage.hold(final, worldId)
        end
        for _, userId in USERS do
            place(userId, final)
        end
        for _, worldId in WORLDS do
            stage.held(final, worldId, 130)
        end
        for _, userId in USERS do
            stage.joined(final, userId, 130)
        end
        for _ = 1, ShopFormat.SETTLE_ROUNDS do
            for _, purchase in purchases do
                if not purchase.granted then
                    presentReceipt(final, purchase)
                end
            end
            stage.sleep(8)
            -- One buyer at a time: a world takes one trade at a time.
            local started = 0
            for _, userId in USERS do
                local trades = redeemVouchers(stage, final, userId)
                started += #trades
                local waited = 0
                local function settled(): boolean
                    for _, trade in trades do
                        if trade.pending.status() == "pending" then
                            return false
                        end
                    end
                    return true
                end
                while not settled() and waited < 30 do
                    stage.sleep(0.5)
                    waited += 0.5
                end
            end
            local granted = true
            for _, purchase in purchases do
                granted = granted and purchase.granted
            end
            if started == 0 and granted then
                break
            end
        end
    end,
}

return worldPurchase
