-- The deliveries of the inbox and the request budget of the server (requirement E3, review m145,
-- point 4): every write the module sends counts against the window the instances of the server
-- share, and a delivery, a write that can wait, is put off while the server's budget is low.
local Kura = require("./roblox_packages/Kura")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createBudget = require("../../src/core/budget/createBudget")
local createInbox = require("./createInbox")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createStore = require("../../src/core/store/createStore")

local SENDER, RECEIVER = 1234567890, 1234567891

type Coins = { balance: number }

return function(spec: SpecTypes.Spec)
    spec.test("a burst of transfers counts every write, and deliveries wait while the budget is low", function(expect)
        local world = createMemoryWorld()
        local services = world.server("job")
        -- A fake budget port: the server's budget is what the spec says, and one player is here.
        local left = 1000
        services.budget = {
            available = function(_: Kura.RequestType): number
                return left
            end,
            players = function(): number
                return 1
            end,
        }
        -- Every write this server sends, whoever sends it, by the second it left in.
        local writes: { number } = {}
        local function wrote()
            table.insert(writes, math.floor(services.clocks.clock()))
        end
        -- The writes of the last window, as the budget counts them.
        local function lastMinute(): number
            local count = 0
            for _, second in writes do
                if second > services.clocks.clock() - 60 then
                    count += 1
                end
            end
            return count
        end
        local get = services.dataStores.get
        services.dataStores = table.clone(services.dataStores)
        services.dataStores.get = function(name: string): Kura.DataStore
            local store = get(name)
            local remove = store.RemoveAsync
            return {
                UpdateAsync = function(_: Kura.DataStore, key: string, transform: Kura.Transform)
                    wrote()
                    return store:UpdateAsync(key, transform)
                end,
                SetAsync = function(_: Kura.DataStore, key: string, value: unknown): string
                    wrote()
                    return store:SetAsync(key, value)
                end,
                RemoveAsync = if remove ~= nil
                    then function(_: Kura.DataStore, key: string)
                        wrote()
                        return remove(store, key)
                    end
                    else nil,
            }
        end

        local store = createStore({ services = services, storeName = "players" })
        local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 100 } })
        local inbox = createInbox(store)
        local give = coins.operation({
            name = "Coins.give",
            run = function(data, amount: number): (Coins?, nil)
                if data.balance < amount then
                    return nil, nil
                end
                return { balance = data.balance - amount }, nil
            end,
        })
        local receive = coins.operation({
            name = "Coins.receive",
            run = function(data, amount: number): (Coins?, nil)
                return { balance = data.balance + amount }, nil
            end,
        })
        local gift = inbox.transfer({ name = "Coins.gift", debit = give, credit = receive })
        expect.truthy(store.loadAsync(SENDER).ok)
        local budget = createBudget(services, 0.5)

        -- The receiver is on no server: each delivery is a write of this server into their key.
        for _ = 1, 5 do
            inbox.send(SENDER, RECEIVER, gift, 5)
        end
        world.advance(30)
        local name = store.nameOf(RECEIVER)
        expect.truthy(world.stored(name.store, name.key) ~= nil, "the deposits reached the receiver")
        expect.truthy(#writes > 5, "the saves of the sender and the deposits")
        expect.equal(budget.used(), lastMinute(), "every write that left is counted, once")

        -- The server's budget runs low: the next delivery is put off, not sent.
        left = 0
        local before = world.stored(name.store, name.key)
        inbox.send(SENDER, RECEIVER, gift, 5)
        world.advance(30)
        expect.equal(world.stored(name.store, name.key), before, "no delivery while the budget is low")
        left = 1000
        world.advance(30)
        expect.truthy(world.stored(name.store, name.key) ~= before, "delivered once the budget is back")
        expect.equal(budget.used(), lastMinute(), "still every write, once")
    end)
end
