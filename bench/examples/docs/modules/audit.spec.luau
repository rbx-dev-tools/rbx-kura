local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local createAudit = require("./audit")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("each operation becomes an event, posted in a batch", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local store = Kura.createStore({ services = services, storeName = "docs" })
        local posted: { unknown } = {}
        local audit = createAudit(store, {
            GetService = function(_: unknown, _: string)
                return {
                    JSONEncode = function(_: unknown, batch: unknown): unknown
                        return batch
                    end,
                    PostAsync = function(_: unknown, _: string, body: unknown)
                        table.insert(posted, body)
                    end,
                }
            end,
        })
        type Coins = { balance: number }
        local coins = store.slice<<Coins>>({
            key = "coins",
            default = { balance = 0 },
            valuables = {
                coins = function(data)
                    return data.balance
                end,
            },
        })
        local earn = coins.operation({
            name = "Coins.earn",
            run = function(data, amount: number)
                return { balance = data.balance + amount }, nil
            end,
        })
        expect.truthy(store.loadAsync(USER).ok)
        store.apply(USER, earn, 5)
        coins.update(USER, function(data)
            return { balance = data.balance + 1 }
        end)
        world.advance(61)
        expect.equal(#posted, 1)
        expect.equal(audit.stats().emitted, 1, "a plain update is no event")
        expect.equal(audit.stats().sent, 1)
        expect.equal(world.failures, {})
    end)
end
