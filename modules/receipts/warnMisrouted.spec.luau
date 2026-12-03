-- One ProcessReceipt per server (review m145, point 5): a game with two stores that each made a
-- receipts module and each assigned `MarketplaceService.ProcessReceipt` keeps only the second
-- assignment, and the products of the first reach a module that has no handler for them. The
-- module says so, naming the store whose receipts handle the product.
local Kura = require("./roblox_packages/Kura")
local ReceiptTypes = require("./ReceiptTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local anyHasText = require("../../bench/libraries/anyHasText")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createReceipts = require("./createReceipts")
local createStore = require("../../src/core/store/createStore")

local USER = 1234567890
local COINS, PET = 1234567001, 1234567002

type Count = { count: number }

return function(spec: SpecTypes.Spec)
    spec.test("a receipt routed to the receipts of another store is answered later, with why", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        local function shop(storeName: string, productId: number): (Kura.Store, ReceiptTypes.Receipts)
            local store = createStore({ services = services, storeName = storeName })
            local slice = store.slice<<Count>>({ key = "bought", default = { count = 0 } })
            local buy = slice.action({
                name = "Bought.one",
                run = function(data): (Count?, nil)
                    return { count = data.count + 1 }, nil
                end,
            })
            local receipts = createReceipts(store)
            receipts.handle(productId, buy, function(_: ReceiptTypes.ReceiptInfo): nil
                return nil
            end)
            return store, receipts
        end
        local players, playerReceipts = shop("players", COINS)
        local pets, petReceipts = shop("pets", PET)
        expect.truthy(players.loadAsync(USER).ok)
        expect.truthy(pets.loadAsync(USER).ok)

        -- The pets' script assigned ProcessReceipt last: every receipt reaches the pets' module.
        local answer = petReceipts.processAsync({ PurchaseId = "r1", PlayerId = USER, ProductId = COINS })
        expect.equal(answer, "NotProcessedYet", "never granted by a module that has no handler")
        expect.truthy(
            anyHasText(world.warnings, 'the product 1234567001 is handled by the receipts of the store "players"'),
            "the warning names the store that handles it"
        )
        expect.truthy(anyHasText(world.warnings, "one ProcessReceipt"), "and says why")
        expect.equal(
            playerReceipts.processAsync({ PurchaseId = "r1", PlayerId = USER, ProductId = COINS }),
            "PurchaseGranted",
            "routed right, it is granted"
        )
    end)
end
