local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local coinLog = require("./coinLog")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("each operation that moves coins logs one line, until the log is stopped", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "mygame" })
        local coins = store.slice<<{ balance: number }>>({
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
        local lines: { string } = {}
        local stop = coinLog(store, function(line)
            table.insert(lines, line)
        end)
        expect.truthy(store.loadAsync(USER).ok)
        store.apply(USER, earn, 10)
        expect.equal(lines, { "Coins.earn: 10 coins for 1234567890, 10 now" })
        stop()
        store.apply(USER, earn, 5)
        expect.equal(#lines, 1, "stopped")
        expect.equal(world.failures, {})
    end)
end
