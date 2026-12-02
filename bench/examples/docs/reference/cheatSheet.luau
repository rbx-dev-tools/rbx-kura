-- API reference page: the cheat sheet, the calls a game uses most, one line each. The spec plays
-- it on the memory world and checks the answers its comments give.
local Inbox = require("../../../../modules/inbox")
local Kura = require("../../../../src")
local Orders = require("../../../../modules/orders")
local Receipts = require("../../../../modules/receipts")

type Player = { UserId: number }

-- `print` is the spec's, which keeps what the page prints.
return function(services: Kura.Services, print: (...unknown) -> ())
    --- page
    -- One store per game, created once, before anything else.
    local store = Kura.createStore({ services = services, storeName = "mygame" }) -- shown: local store = Kura.createStore({ storeName = "mygame" })

    -- A slice: a key and a default. A new player starts with the default.
    type Coins = { balance: number }
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })

    -- An operation: a named change. It returns the new data, then a result; nil refuses.
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            return { balance = data.balance + amount }, data.balance + amount
        end,
    })
    local spend = coins.operation({
        name = "Coins.spend",
        run = function(data, amount: number): (Coins?, number)
            if data.balance < amount then
                return nil, data.balance -- refused: not enough coins
            end
            return { balance = data.balance - amount }, data.balance - amount
        end,
    })

    -- A change of shape after release: a migration step, appended to the list, never edited.
    type BagV0 = { gold: number? }
    local bag = store.slice<<{ coins: number }>>({
        key = "bag",
        default = { coins = 0 },
        migrations = {
            {
                up = function(old: BagV0)
                    return { coins = old.gold or 0 }
                end,
            },
        },
    })

    -- The modules a game turns on, right after the store.
    local receipts = Receipts.create(store) -- developer products
    local inbox = Inbox.create(store) -- gifts between players
    local orders = Orders.create(store) -- admin changes to any player

    -- Display: called for every loaded player, then after every change.
    coins.observe(function(id, data)
        print(id, data.balance) -- 1234567890 0, then 1234567890 100...
    end)
    -- React: the new value, the old one, and the operation that made it.
    coins.changed(function(id, new, old, operation)
        print(id, old.balance, "->", new.balance, operation) -- 1234567890 0 -> 100 Coins.earn
    end)
    -- Just before each save: hand over state the game keeps outside its data.
    store.beforeSave(function(_id, _last) end) -- play time, ammo on a tool...

    -- Load each player who joins, save and release each player who leaves. Last line of setup.
    Kura.bindPlayersAsync(store)

    -- In your game code, for one player who joined:
    local function play(player: Player)
        local userId = player.UserId
        -- Wait until their data is loaded (yields).
        print(store.waitForLoadAsync(userId, 10)) --> { ok = true, value = session }
        -- Change.
        print(store.apply(userId, earn, 100)) --> { ok = true, value = 100, data = { balance = 100 } }
        -- Refused: nothing changes, and `detail` is what `run` returned second.
        print(store.apply(userId, spend, 500)) --> { ok = false, reason = "Refused", detail = 100 }
        -- Several changes, all or nothing.
        print(store.applyAll({ store.step(userId, spend, 10), store.step(userId, earn, 1) }))
        --> { ok = true, value = { 90, 91 }, data = { { balance = 91 }, { balance = 91 } } }
        -- Read now, from memory; nil when the player is not loaded.
        print(store.read(userId, coins)) --> { balance = 91 }
        -- Save now (yields). The library also saves on its own, every 10 seconds and at the end.
        print(store.saveAsync(userId)) --> "Saved"
    end
    --- end
    return { store = store, bag = bag, receipts = receipts, inbox = inbox, orders = orders, play = play }
end
