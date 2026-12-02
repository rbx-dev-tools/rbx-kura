local SpecTypes = require("../../../spec/SpecTypes")
local coins = require("./coins")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("each call answers what the page shows, and the key holds what it shows", function(expect)
        local opened = openStore()
        local shown = coins(opened.store, { UserId = USER })
        expect.equal(shown.data, { balance = 0 }, "a new player starts with the default")
        expect.equal(shown.earned, { ok = true, value = 25, data = { balance = 25 } })
        expect.equal(shown.spent, { ok = false, reason = "Refused", detail = "NotEnough" })
        expect.equal(opened.store.saveAsync(USER), "Saved")
        expect.equal(opened.stored(USER).data, { coins = { balance = 25 } }, "the refusal stored nothing")
        expect.equal(opened.world.failures, {})
    end)
end
