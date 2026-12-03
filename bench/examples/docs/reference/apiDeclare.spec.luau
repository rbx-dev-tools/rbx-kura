local SpecTypes = require("../../../spec/SpecTypes")
local apiDeclare = require("./apiDeclare")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the declarations of the page give the slice, its operations and the schema", function(expect)
        local opened = openStore()
        local store = opened.store
        local shown = apiDeclare(store)
        expect.equal(shown.schema.coins, { serializer = 0, version = 0, switch = "schema.coins.serializer0.v0" })
        expect.truthy(store.loadAsync(USER).ok)
        expect.equal(store.apply(USER, shown.earn, 10), { ok = true, data = { balance = 10 } })
        expect.equal(store.apply(USER, shown.claimDaily), { ok = true, data = { balance = 110 } })
        expect.equal(shown.coins.key, "coins")
        expect.equal(opened.world.failures, {})
    end)
end
