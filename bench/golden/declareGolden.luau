-- The game whose records are golden (requirement A35): the slices every later build declares,
-- whose declarations may only grow as a minor version allows (a migration step appended, a field
-- added to a default, a slice added). With `legacy`, the build before the migration of `level`:
-- the level stored as a bare number, as an older build wrote it. Every build turns on the modules
-- that store a zone in the record (design 38.5): transactions, receipts, the inbox and orders.
local GoldenFormat = require("./GoldenFormat")
local GoldenTypes = require("./GoldenTypes")
local KuraTypes = require("../../src/KuraTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local asTable = require("../../src/libraries/asTable")
local bytesSerializer = require("../../src/serializers/bytesSerializer")
local createInbox = require("../../modules/inbox/createInbox")
local createOrders = require("../../modules/orders/createOrders")
local createReceipts = require("../../modules/receipts/createReceipts")
local createStore = require("../../src/core/store/createStore")
local createTransactions = require("../../modules/transactions/createTransactions")
local recordSerializer = require("../../src/serializers/recordSerializer")

-- A bag of items sold and bought: any table with a table of owned items and a list.
local function validBag(value: unknown): boolean
    local fields = asTable(value)
    return fields ~= nil and asTable(fields.owned) ~= nil and asTable(fields.items) ~= nil
end

local function declareGolden(world: TestingTypes.MemoryWorld, jobId: string, legacy: boolean): GoldenTypes.Golden
    local services = world.server(jobId)
    local store = createStore({
        services = services,
        storeName = GoldenFormat.STORE_NAME,
    })
    -- Registered before any record is loaded, as every module asks.
    local transactions = createTransactions(store)
    local receipts = createReceipts(store)
    local inbox = createInbox(store)
    local orders = createOrders(store)
    local coins = store.slice<<GoldenTypes.Coins>>({
        key = "coins",
        default = { balance = 0 },
        valuables = {
            coins = function(data: GoldenTypes.Coins): number
                return data.balance
            end,
        },
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data: GoldenTypes.Coins, args: GoldenTypes.Amount): (GoldenTypes.Coins?, nil)
            return { balance = data.balance + args.amount }, nil
        end,
    })
    local give = coins.operation({
        name = "Coins.give",
        run = function(data: GoldenTypes.Coins, args: GoldenTypes.Amount): (GoldenTypes.Coins?, string?)
            if data.balance < args.amount then
                return nil, "NotEnough"
            end
            return { balance = data.balance - args.amount }, nil
        end,
    })
    receipts.handle(GoldenFormat.PRODUCT, earn, function(): GoldenTypes.Amount
        return { amount = GoldenFormat.PRODUCT_COINS }
    end)
    local bag = store.slice<<GoldenTypes.Bag>>({
        key = "bag",
        default = { owned = { starter = true }, items = {} },
        validate = validBag,
    })
    local settings = store.slice<<GoldenTypes.Settings>>({
        key = "settings",
        default = { music = true, volume = 5 },
        reconcile = true,
    })
    local level: KuraTypes.Slice<GoldenTypes.Level>? = nil
    local legacyLevel: KuraTypes.Slice<number>? = nil
    if legacy then
        legacyLevel = store.slice<<number>>({ key = "level", default = 1 })
    else
        level = store.slice<<GoldenTypes.Level>>({
            key = "level",
            default = { level = 1 },
            migrations = {
                {
                    up = function(old: unknown): unknown
                        return { level = if type(old) == "number" then old else 1 }
                    end,
                },
            },
        })
    end
    local shape: GoldenTypes.Badge = { stars = 0, image = "" }
    local badge = store.slice<<GoldenTypes.Badge>>({
        key = "badge",
        default = shape,
        serializer = recordSerializer(shape, { image = bytesSerializer }),
    })
    return {
        services = services,
        store = store,
        coins = coins,
        bag = bag,
        settings = settings,
        badge = badge,
        level = level,
        legacyLevel = legacyLevel,
        earn = earn,
        give = give,
        transactions = transactions,
        receipts = receipts,
        inbox = inbox,
        orders = orders,
        gift = inbox.transfer({ name = "Coins.gift", debit = give, credit = earn }),
    }
end

return declareGolden
