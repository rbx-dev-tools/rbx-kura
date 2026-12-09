-- What a load of a golden record gives for one read (requirement A35): a slice of the golden
-- build, or what a module reads of the record (design 38.5). Yields. The module reads, whose names
-- every later build keeps:
--
--   trades          what `transactions.listAsync` answers: the outcomes the record keeps
--   receipts.again  what `receipts.processAsync` answers for the golden purchase, delivered again:
--                   granted, and granted once (a read of `coins` after it sees no second grant)
--   orders.again    what `orders.applyAsync` answers for the golden order, placed again: done
--                   already, and applied once
--   gift.again      the coins of the record once one more transfer from the golden player landed
--                   in it: the pair of records still trades through the inbox
--
-- Nil for a name it does not know, which loses whatever was written.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local awaitGolden = require("./awaitGolden")

local function readGolden(
    world: TestingTypes.MemoryWorld,
    golden: GoldenTypes.Golden,
    id: KuraTypes.Id,
    slice: string
): unknown
    local store = golden.store
    local answer: unknown = nil
    if slice == "coins" then
        return store.read(id, golden.coins)
    elseif slice == "bag" then
        return store.read(id, golden.bag)
    elseif slice == "settings" then
        return store.read(id, golden.settings)
    elseif slice == "badge" then
        return store.read(id, golden.badge)
    elseif slice == "level" then
        local level = golden.level
        return if level ~= nil then store.read(id, level) else nil
    elseif slice == "trades" then
        awaitGolden(world, golden, function()
            local listed = golden.transactions.listAsync(id)
            answer = if listed.ok then listed.value else listed.reason
        end)
    elseif slice == "receipts.again" and type(id) == "number" then
        awaitGolden(world, golden, function()
            answer = golden.receipts.processAsync({
                PurchaseId = GoldenFormat.PURCHASE_ID,
                PlayerId = id,
                ProductId = GoldenFormat.PRODUCT,
            })
        end)
    elseif slice == "orders.again" then
        awaitGolden(world, golden, function()
            local amount: GoldenTypes.Amount = { amount = GoldenFormat.ORDER_COINS }
            answer = golden.orders.applyAsync(id, GoldenFormat.ORDER_ID, golden.earn, amount, { by = "support" })
        end)
    elseif slice == "gift.again" then
        local amount: GoldenTypes.Amount = { amount = GoldenFormat.GIFT_COINS }
        golden.inbox.send(GoldenFormat.PLAYER, id, golden.gift, amount)
        world.advance(GoldenFormat.GIFT_SECONDS)
        answer = store.read(id, golden.coins)
    end
    return answer
end

return readGolden
