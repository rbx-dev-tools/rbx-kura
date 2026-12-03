local SpecTypes = require("../../../spec/SpecTypes")
local apiResults = require("./apiResults")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a refused operation is read through its reason and its detail", function(expect)
        local opened = openStore()
        expect.equal(apiResults(opened.store, USER), { ok = false, reason = "Refused", detail = "NotEnough" })
        expect.equal(opened.world.failures, {})
    end)
end
