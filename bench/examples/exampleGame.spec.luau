-- The example game of the getting started page, run on the memory world through the two public
-- entries only (the main one and `testing`), and compared with the copy the page shows.
local PlayerData = require("../../src")
local SpecTypes = require("../spec/SpecTypes")
local Testing = require("../../src/testing")
local createExampleGame = require("./exampleGame")
local fs = require("@lune/fs")

local ALICE = 1234567890
local BOB = 1234567891
local COINS_PRODUCT = 1234567890
local PAGE = "docs/getting-started.md"
local EXAMPLE = "bench/examples/exampleGame.luau"

local function receipt(purchaseId: string, userId: number): PlayerData.ReceiptInfo
    return { PurchaseId = purchaseId, PlayerId = userId, ProductId = COINS_PRODUCT }
end

return function(spec: SpecTypes.Spec)
    spec.test("coins are earned, a sword is bought all or nothing, and the reasons read well", function(expect)
        local world = Testing.createMemoryWorld()
        local game = createExampleGame(world.server("server-a"))
        expect.equal(game.balanceOf(ALICE), nil, "not loaded yet")
        expect.truthy(game.playerData.loadAsync(ALICE).ok)
        expect.equal(game.balanceOf(ALICE), 0)

        local poor = game.buySword(ALICE, "sword-1")
        expect.equal(poor.ok, false)
        expect.equal(if poor.ok then nil else game.explain(poor.reason), "You cannot afford this.")
        local held = game.playerData.read(ALICE, game.inventory)
        expect.equal(held and held.items, {}, "no item without the coins")

        expect.equal(game.playerData.apply(ALICE, game.earn, 250).ok, true)
        expect.equal(game.buySword(ALICE, "sword-1").ok, true)
        expect.equal(game.balanceOf(ALICE), 150)
        local twice = game.buySword(ALICE, "sword-1")
        expect.equal(twice.ok, false, "the same item id is refused")
        expect.equal(game.balanceOf(ALICE), 150, "and the coins of that purchase stay")
        held = game.playerData.read(ALICE, game.inventory)
        expect.equal(held and held.items, { ["sword-1"] = { kind = "sword", level = 1 } })

        expect.equal(game.playerData.saveAsync(ALICE), "Saved")
        expect.equal(#world.failures, 0, table.concat(world.failures, "\n"))
    end)

    spec.test("a developer product is granted once, and found again by the next server", function(expect)
        local world = Testing.createMemoryWorld()
        local a = createExampleGame(world.server("server-a"))
        local loaded = a.playerData.loadAsync(ALICE)
        expect.truthy(loaded.ok)
        expect.equal(a.processReceipt(receipt("purchase-1", ALICE)), "PurchaseGranted")
        expect.equal(a.balanceOf(ALICE), 500)
        expect.equal(a.processReceipt(receipt("purchase-1", ALICE)), "PurchaseGranted", "asked again")
        expect.equal(a.balanceOf(ALICE), 500, "granted once")
        expect.equal(a.processReceipt(receipt("purchase-2", BOB)), "NotProcessedYet", "the buyer is not loaded")
        if loaded.ok then
            expect.equal(a.playerData.releaseAsync(loaded.value), "Saved")
        end

        local b = createExampleGame(world.server("server-b"))
        expect.truthy(b.playerData.loadAsync(ALICE).ok)
        expect.equal(b.processReceipt(receipt("purchase-1", ALICE)), "PurchaseGranted", "known from the key")
        expect.equal(b.balanceOf(ALICE), 500)
        expect.equal(#world.failures, 0, table.concat(world.failures, "\n"))
    end)

    spec.test("a gift leaves the sender at once and reaches the receiver", function(expect)
        local world = Testing.createMemoryWorld()
        local game = createExampleGame(world.server("server-a"))
        expect.truthy(game.playerData.loadAsync(ALICE).ok)
        expect.truthy(game.playerData.loadAsync(BOB).ok)
        game.playerData.apply(ALICE, game.earn, 80)

        local tooMuch = game.sendGift(ALICE, BOB, 500)
        local refused = tooMuch.result()
        expect.equal(refused ~= nil and not refused.ok, true, "a gift the sender cannot afford settles at once")
        expect.equal(game.balanceOf(ALICE), 80)

        local gift = game.sendGift(ALICE, BOB, 50)
        expect.equal(game.balanceOf(ALICE), 30, "the debit is in memory at once")
        local settled: { boolean } = {}
        gift.settled(function(result)
            table.insert(settled, result.ok)
        end)
        world.advance(60)
        expect.equal(settled, { true }, "delivered")
        expect.equal(game.balanceOf(BOB), 50)
        expect.equal(#world.failures, 0, table.concat(world.failures, "\n"))
    end)

    spec.test("the getting started page shows this very file", function(expect)
        local example = string.gsub(fs.readFile(EXAMPLE), "\r\n", "\n")
        local page = string.gsub(fs.readFile(PAGE), "\r\n", "\n")
        local shown = string.find(page, "```luau\n" .. example .. "```", 1, true)
        expect.truthy(shown ~= nil, `{PAGE} must hold {EXAMPLE} word for word, in one luau block`)
    end)
end
