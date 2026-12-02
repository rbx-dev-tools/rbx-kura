-- The game the record overhead is measured on: one server of a memory world whose JSON encoder is
-- the emulation of HttpService:JSONEncode, a slice of coins that are value, and, unless `coreOnly`,
-- the modules most games turn on: receipts for developer products, the inbox for gifts between
-- players, and orders for support. Nothing waits for real: `run` starts a call and moves the
-- world's clock one second.
local OverheadFormat = require("./OverheadFormat")
local OverheadTypes = require("./OverheadTypes")
local createInbox = require("../../src/modules/inbox/createInbox")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createOrders = require("../../src/modules/orders/createOrders")
local createPlayerData = require("../../src/core/store/createPlayerData")
local createReceipts = require("../../src/modules/receipts/createReceipts")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")

type Coins = OverheadTypes.Coins
type Amount = OverheadTypes.Amount

local function createOverheadGame(coreOnly: boolean): OverheadTypes.Game
    local world = createMemoryWorld({ encode = encodeRobloxJson })
    local services = world.server(OverheadFormat.JOB)
    local playerData = createPlayerData({ services = services, game = "spec", dataVersion = 1, environment = "test" })
    local receipts = if coreOnly then nil else createReceipts(playerData)
    local inbox = if coreOnly then nil else createInbox(playerData)
    local orders = if coreOnly then nil else createOrders(playerData)
    local coins = playerData.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    coins.total("coins", function(data: Coins): number
        return data.balance
    end)
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data: Coins, args: Amount): (Coins?, nil)
            return { balance = data.balance + args.amount }, nil
        end,
    })
    local give = coins.operation({
        name = "Coins.give",
        run = function(data: Coins, args: Amount): (Coins?, string?)
            if data.balance < args.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - args.amount }, nil
        end,
    })
    local gift = if inbox then inbox.transfer({ name = "Coins.gift", debit = give, credit = earn }) else nil
    if receipts ~= nil then
        receipts.handle(OverheadFormat.PRODUCT, earn, function(): Amount
            return { amount = 100 }
        end)
    end
    return {
        world = world,
        services = services,
        playerData = playerData,
        receipts = receipts,
        inbox = inbox,
        orders = orders,
        gift = gift,
        run = function(fn: () -> ())
            services.tasks.spawn(fn)
            world.advance(1)
        end,
        stored = function(userId: number): unknown
            local name = playerData.nameOf(userId)
            return world.stored(name.store, name.key)
        end,
    }
end

return createOverheadGame
