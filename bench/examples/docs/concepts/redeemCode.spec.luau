local SpecTypes = require("../../../spec/SpecTypes")
local openStore = require("../openStore")
local redeemCode = require("./redeemCode")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a code is granted once, and the claim is stored with the coins", function(expect)
        local opened = openStore()
        local first, again = redeemCode(opened.store, { UserId = USER })
        expect.equal(first, { ok = true, value = 50, data = { balance = 50, claimed = { SUMMER = true } } })
        expect.equal(again, { ok = false, reason = "Refused", detail = "AlreadyClaimed" })
        expect.equal(opened.store.saveAsync(USER), "Saved")
        expect.equal(opened.stored(USER).data, { coins = { balance = 50, claimed = { SUMMER = true } } })
        expect.equal(opened.world.failures, {})
    end)
end
