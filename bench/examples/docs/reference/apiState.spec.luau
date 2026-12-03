local SpecTypes = require("../../../spec/SpecTypes")
local apiState = require("./apiState")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("what the store says of a held record matches the comments", function(expect)
        local opened = openStore()
        local store = opened.store
        store.slice({ key = "coins", default = { balance = 0 } })
        expect.truthy(store.loadAsync(USER).ok)
        local said = apiState(store, USER)
        expect.truthy(said.session ~= nil)
        expect.equal(said.state, "Held")
        expect.equal(said.phase, nil)
        expect.truthy(said.info ~= nil)
        expect.truthy(said.saves ~= nil)
        expect.equal(said.can, true)
        expect.equal(said.health, "Healthy")
        expect.equal(said.where, "roblox")
        expect.equal(said.name, { store = "mygame", key = "u1234567890" })
        expect.equal(opened.world.failures, {})
    end)
end
