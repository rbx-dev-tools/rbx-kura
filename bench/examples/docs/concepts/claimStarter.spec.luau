local SpecTypes = require("../../../spec/SpecTypes")
local claimStarter = require("./claimStarter")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the first claim is granted and the second refused, as the page shows", function(expect)
        local opened = openStore()
        local first, again = claimStarter(opened.store, { UserId = USER })
        expect.equal(first, { ok = true, value = 100, data = { starterClaimed = true, gems = 100 } })
        expect.equal(again, { ok = false, reason = "Refused", detail = "AlreadyClaimed" })
    end)
end
