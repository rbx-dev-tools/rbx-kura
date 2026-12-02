local SpecTypes = require("../../../spec/SpecTypes")
local openStore = require("../openStore")
local shopButton = require("./shopButton")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the shop is on once loaded, off while saves fail, on again after a save lands", function(expect)
        local opened = openStore()
        local coins = opened.store.slice({
            key = "coins",
            default = { balance = 0 },
            valuables = {
                coins = function(data: { balance: number }): number
                    return data.balance
                end,
            },
        })
        expect.truthy(opened.store.loadAsync(USER).ok)
        local shown: { boolean } = {}
        shopButton(opened.store, { UserId = USER }, function(_id, enabled)
            table.insert(shown, enabled)
        end)
        expect.equal(shown, { true })
        opened.world.setOutage(true)
        opened.world.advance(40)
        expect.equal(shown[#shown], false, "no save landed for a while")
        local spend = coins.operation({
            name = "Coins.spend",
            run = function(data, price: number)
                return { balance = data.balance - price }, nil
            end,
        })
        expect.equal(
            opened.store.apply(USER, spend, 1),
            { ok = false, reason = "NotConfirmed" },
            "the answer the page shows"
        )
        opened.world.setOutage(false)
        opened.world.advance(20)
        expect.equal(shown[#shown], true, "a save landed again")
    end)
end
