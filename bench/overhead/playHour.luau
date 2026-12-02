-- The typical case: a game with the core, receipts, the inbox and orders, and a player who plays an
-- hour with a friend on the same server: a few purchases, gifts sent and received, one support
-- order. Every call goes through the public API, and the record is the one the library wrote.
-- Returns the stored value of the player's record at the end of the hour, still held.
local OverheadFormat = require("./OverheadFormat")
local OverheadTypes = require("./OverheadTypes")
local createOverheadGame = require("./createOverheadGame")
local namedOperation = require("../transfers/namedOperation")

local function purchaseId(n: number): string
    return string.format(`%0{OverheadFormat.PURCHASE_ID_LENGTH}x`, n)
end

local function playHour(): (unknown, OverheadTypes.Game)
    local game = createOverheadGame(false)
    local receipts, inbox, orders, gift = game.receipts, game.inbox, game.orders, game.gift
    if receipts == nil or inbox == nil or orders == nil or gift == nil then
        error("playHour: the game has no modules", 0)
    end
    local player, friend = OverheadFormat.PLAYER, OverheadFormat.FRIEND
    local failures: { string } = {}
    local function expect(ok: boolean, what: string)
        if not ok then
            table.insert(failures, what)
        end
    end
    for _, userId in { player, friend } do
        game.run(function()
            expect(game.store.loadAsync(userId).ok, `load of {userId}`)
        end)
    end
    local bought = 0
    local function buy(userId: number)
        bought += 1
        local id = purchaseId(bought)
        game.run(function()
            local answer =
                receipts.processAsync({ PurchaseId = id, PlayerId = userId, ProductId = OverheadFormat.PRODUCT })
            expect(answer == "PurchaseGranted", `purchase {id}: {answer}`)
        end)
    end
    for _ = 1, OverheadFormat.PURCHASES do
        buy(player)
    end
    buy(friend)
    local amount = { amount = OverheadFormat.GIFT_AMOUNT }
    for _ = 1, OverheadFormat.GIFTS_SENT do
        game.run(function()
            expect(inbox.send(player, friend, gift, amount).status() ~= "failed", "gift sent")
        end)
    end
    for _ = 1, OverheadFormat.GIFTS_RECEIVED do
        game.run(function()
            expect(inbox.send(friend, player, gift, amount).status() ~= "failed", "gift received")
        end)
    end
    game.run(function()
        local placed = orders.applyAsync(
            player,
            OverheadFormat.ORDER_ID,
            namedOperation("Coins.earn"),
            { amount = 500 },
            { by = "support", note = "compensation for the outage" }
        )
        expect(placed.ok, "order placed")
    end)
    local elapsed = 0
    while elapsed < OverheadFormat.HOUR_SECONDS do
        game.world.advance(OverheadFormat.STEP_SECONDS)
        elapsed += OverheadFormat.STEP_SECONDS
    end
    for _, problem in game.world.failures do
        table.insert(failures, problem)
    end
    if #failures > 0 then
        error("playHour: " .. table.concat(failures, "; "), 0)
    end
    return game.stored(player), game
end

return playHour
