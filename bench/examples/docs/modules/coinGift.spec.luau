local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local coinGift = require("./coinGift")

local ALICE, BOB = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("a gift leaves the sender, waits in the inbox of an offline receiver, and lands once", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "mygame" })
        local coins = store.slice<<{ balance: number }>>({ key = "coins", default = { balance = 0 } })
        local gift = coinGift(store, coins)
        expect.truthy(store.loadAsync(ALICE).ok)
        store.apply(ALICE, gift.receiveCoins, 100)

        local tooMuch = gift.giveTo(ALICE, BOB, 500)
        expect.equal(tooMuch.status(), "failed")
        expect.equal(tooMuch.result(), { ok = false, reason = "Refused", detail = "NotEnough" })
        local sent = gift.giveTo(ALICE, BOB, 40)
        expect.equal(store.read(ALICE, coins), { balance = 60 }, "taken from the sender at once")
        world.advance(30)
        expect.equal(sent.status(), "done")
        expect.equal(sent.result(), { ok = true })

        local function meta(key: string): { [unknown]: unknown }
            local record: { [unknown]: unknown } = asTable(world.stored("mygame", key)) or {}
            return asTable(record.meta) or {}
        end
        local inbox: { [unknown]: unknown } = asTable(meta("u1234567891").inbox) or {}
        local entry: { [unknown]: unknown } = asTable(inbox["player/u1234567890#1800000000001"]) or {}
        expect.equal(entry.operation, "Coins.receive", "the page's stored excerpt")
        expect.equal(entry.args, 40)
        expect.truthy(store.loadAsync(BOB).ok)
        expect.equal(store.read(BOB, coins), { balance = 40 })
        store.saveAsync(BOB)
        expect.equal(meta("u1234567891").inbox, nil)
        expect.equal(meta("u1234567891").applied, { ["player/u1234567890"] = 1800000000001 })
        expect.equal(world.failures, {})
    end)
end
