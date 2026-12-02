local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local calls = require("./calls")

local USER = 1234567890
local FRIEND = 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("every call of the cheat sheet answers what its comment says", function(expect)
        local world = Testing.createMemoryWorld()
        -- The library as the page's script finds it, with the engine of a server of the world.
        local library = table.clone(Kura)
        library.createStore = function(config: Kura.Config): Kura.Store
            local given = table.clone(config)
            given.services = world.server("server-a")
            return Kura.createStore(given)
        end
        local shown = calls(library, { UserId = USER }, {
            PlayerId = USER,
            ProductId = 1234567890,
            PurchaseId = "a1b2c3",
            CurrencySpent = 10,
            CurrencyType = "Robux",
            PlaceIdWherePurchased = 1234567890,
        }, { UserId = FRIEND })
        expect.truthy(shown.session.ok, "waitForLoadAsync answers the session")
        expect.equal(shown.earned, { ok = true, data = { balance = 10 } })
        expect.equal(shown.spent, { ok = false, reason = "Refused", detail = "NotEnough" })
        expect.truthy(shown.both.ok)
        expect.equal(shown.now, { balance = 15 })
        expect.equal(shown.can, true)
        expect.equal(shown.answer, "PurchaseGranted")
        expect.equal(shown.saved, "Saved")
        expect.equal(shown.store.read(USER, shown.coins), { balance = 510 }, "15, minus 5 sent, plus 500 bought")
        expect.equal(shown.store.read(FRIEND, shown.coins), { balance = 5 })
        expect.equal(world.failures, {})
    end)
end
