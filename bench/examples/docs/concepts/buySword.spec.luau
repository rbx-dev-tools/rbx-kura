local SpecTypes = require("../../../spec/SpecTypes")
local buySword = require("./buySword")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("both steps are kept, then both refused, with the answers the page shows", function(expect)
        local opened = openStore()
        local bought, again = buySword(opened.store, { UserId = USER })
        local left: { unknown } = { { balance = 50 }, { items = { Sword = true } } }
        expect.equal(bought, { ok = true, value = {}, data = left })
        expect.equal(again, {
            ok = false,
            reason = "Refused",
            detail = "NotEnough",
            step = {
                index = 1,
                operation = "Coins.spend",
                slice = "coins",
                cause = { kind = "refused", result = "NotEnough" },
            },
        })
        expect.equal(opened.store.saveAsync(USER), "Saved")
        expect.equal(opened.stored(USER).data, { coins = { balance = 50 }, inventory = { items = { Sword = true } } })
    end)
end
