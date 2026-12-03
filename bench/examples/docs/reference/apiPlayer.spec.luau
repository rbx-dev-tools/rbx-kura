local SpecTypes = require("../../../spec/SpecTypes")
local apiPlayer = require("./apiPlayer")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player handle answers as the store does for that player", function(expect)
        local opened = openStore()
        local shown = apiPlayer(opened.store, { UserId = USER })
        expect.equal(shown.ready, true)
        expect.equal(shown.mine, { balance = 0 })
        expect.equal(shown.earned, { ok = true, data = { balance = 10 } })
        expect.equal(shown.both, true)
        expect.equal(shown.now, { balance = 15 })
        expect.equal(opened.world.failures, {})
    end)
end
