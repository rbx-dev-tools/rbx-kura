local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local shopRules = require("./shopRules")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a closed shop refuses, a plain update of the coins is refused, a sale is logged", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local lines: { string } = {}
        local rules = shopRules(store, function(line: string)
            table.insert(lines, line)
        end)
        local earn = rules.coins.operation({
            name = "Coins.earn",
            run = function(data, amount: number)
                return { balance = data.balance + amount }, nil
            end,
        })
        local loaded = store.loadAsync(USER)
        expect.truthy(loaded.ok)
        expect.truthy(store.apply(USER, earn, 100).ok)

        rules.shop.open = false
        local closed = store.apply(USER, rules.buy, 30)
        expect.equal(if closed.ok then nil else closed.reason, "Closed")
        rules.shop.open = true
        expect.truthy(store.apply(USER, rules.buy, 30).ok)

        local updated = rules.coins.update(USER, function(data)
            return { balance = data.balance + 1000 }
        end)
        expect.equal(if updated.ok then nil else updated.reason, "Refused")
        expect.equal(store.read(USER, rules.coins), { balance = 70 })
        expect.equal(lines, {
            `Coins.earn: 100 coins for {USER}, 100 left`,
            `Shop.buy: -30 coins for {USER}, 70 left`,
        })
        if loaded.ok then
            store.releaseAsync(loaded.value)
        end
        expect.equal(world.failures, {})
    end)
end
