local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local turnOffTrades = require("./turnOffTrades")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("closed trades are refused, other operations are not", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local bag = store.slice({ key = "bag", default = { count = 0 } })
        local function add(name: string)
            return bag.operation({
                name = name,
                run = function(data, amount: number)
                    return { count = data.count + amount }, nil
                end,
            })
        end
        local take, other = add("Bag.take"), add("Bag.find")
        turnOffTrades(store, function(): boolean
            return false
        end)
        expect.truthy(store.loadAsync(USER).ok)
        local closed = store.apply(USER, take, 1)
        expect.equal(if closed.ok then nil else closed.reason, "Closed")
        expect.truthy(store.apply(USER, other, 1).ok)
    end)
end
