local SpecTypes = require("../../../spec/SpecTypes")
local apiHooks = require("./apiHooks")
local openStore = require("../openStore")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the hooks of the page refuse, observe and hear the saves", function(expect)
        local opened = openStore()
        local store = opened.store
        local coins = store.slice({ key = "coins", default = { balance = 10 } })
        local spend = coins.operation({
            name = "Coins.spend",
            run = function(data, price: number)
                data.balance -= price
                return data, nil
            end,
        })
        local heard = apiHooks(store)
        expect.truthy(store.loadAsync(USER).ok)
        local spent = store.apply(USER, spend, 5)
        expect.equal(spent.ok, false)
        expect.equal(if spent.ok then nil else spent.reason, "Closed", "the shop is closed")
        expect.equal(store.saveAsync(USER), "Saved")
        expect.equal(heard, { "Saved" })
        expect.equal(opened.world.failures, {})
    end)
end
