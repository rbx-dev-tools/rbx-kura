-- Cheat sheet: the calls a game uses most, one or a few lines each. The whole file runs as one
-- server script in its spec; the page shows each piece under its heading.
local DocsTypes = require("../DocsTypes")
local Inbox = require("../../../../modules/inbox")
local Receipts = require("../../../../modules/receipts")

type Player = { UserId: number }

return function(Kura: DocsTypes.Library, player: Player, receiptInfo: Receipts.ReceiptInfo, friend: Player)
    local userId = player.UserId
    --- page
    --- piece setup
    local store = Kura.createStore({ storeName = "mygame" }) -- one store for the whole game

    type Coins = { balance: number }
    local coins = store.slice<<Coins>>({
        key = "coins", -- one part of every player's data
        default = { balance = 0 }, -- what a new player starts with
        -- what a player can buy, trade or lose
        valuables = {
            coins = function(data)
                return data.balance
            end,
        },
    })

    local earn = coins.operation({ -- a named change
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })

    local spend = coins.operation({ -- a change that can say no
        name = "Coins.spend",
        run = function(data, price: number): (Coins?, string?)
            if data.balance < price then
                return nil, "NotEnough"
            end
            data.balance -= price
            return data, nil
        end,
    })

    local settings = store.slice({ key = "settings", default = { music = true } })
    --- end piece
    --- piece modules
    local receipts = Receipts.create(store) -- developer products
    receipts.handle(1234567890, earn, function() -- product 1234567890 runs `earn` with 500
        return 500
    end)

    local inbox = Inbox.create(store) -- gifts to any player, online or not
    local giftCoins = inbox.transfer({ name = "Coins.gift", debit = spend, credit = earn })
    --- end piece
    --- piece players
    Kura.bindPlayers(store, { -- load on join, save on leave
        loadFailed = "Your data could not be loaded. Please rejoin.",
        sessionLost = "You joined another server.",
    })

    store.observe(function(id) -- once per loaded player
        print("loaded", id)
        return function() -- when their session ends
            print("gone", id)
        end
    end)
    --- end piece
    --- end
    store.loadAsync(userId)
    store.loadAsync(friend.UserId)
    --- page
    --- piece players

    local session = store.waitForLoadAsync(userId, 30) -- yields until the player is loaded
    --- end piece
    --- piece change
    local earned = store.apply(userId, earn, 10) -- { ok = true, data = { balance = 10 } }
    local spent = store.apply(userId, spend, 99) -- { ok = false, reason = "Refused", detail = "NotEnough" }

    local both = store.applyAll({ -- all or nothing
        store.step(userId, earn, 5),
        store.edit(userId, settings, function(data: { music: boolean })
            data.music = not data.music
            return data
        end),
    })

    settings.update(userId, function(data) -- a plain change, no name
        data.music = not data.music
        return data
    end)
    --- end piece
    --- piece read
    local now = store.read(userId, coins) -- { balance = 15 }, or nil when not loaded

    local stop = coins.observe(function(id, data) -- now for every loaded player, then at each change
        print(id, data.balance)
    end)

    coins.changed(function(id, new, old) -- at each change only
        print(id, old.balance, "->", new.balance)
    end)
    --- end piece
    --- piece value
    local can = store.canMoveValue(userId) -- false for a moment while saves fail

    inbox.send(userId, friend.UserId, giftCoins, 5) -- 5 coins leave now, arrive exactly once

    local answer = receipts.processAsync(receiptInfo) -- "PurchaseGranted" once the grant is saved
    --- end piece
    --- piece saving
    store.beforeSave(function(id, last, reason) -- before each save; `last` for the final one
        if last then
            print(id, "leaves:", reason)
        end
    end)

    local saved = store.saveAsync(userId) -- "Saved", "NotOwned", "Failed" or "Unknown"

    store.signals.problem.connect(function(problem) -- every save or trade problem, also printed
        print(problem.kind, problem.key, problem.detail) -- "SaveFailed", "u1234567890", "..."
    end)
    --- end piece
    --- end
    stop()
    return {
        store = store,
        coins = coins,
        session = session,
        earned = earned,
        spent = spent,
        both = both,
        now = now,
        can = can,
        answer = answer,
        saved = saved,
    }
end
