-- Trades page: a trade window between two players of one server.

--- page
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local Transactions = require("../../../../modules/transactions") -- shown: local Transactions = require(game:GetService("ServerStorage").Packages.Transactions)

type Coins = { balance: number }
type Swords = { owned: { [string]: boolean } }
-- What one side puts in the window.
type Offer = { swords: { string }, coins: number }
type Window = {
    players: { number },
    offers: { [number]: Offer },
    accepted: { [number]: boolean },
    -- Set once both accepted: the window no longer changes.
    trade: Kura.Pending<nil>?,
}

return function(store: Kura.Store)
    local transactions = Transactions.create(store)
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
    local swords = store.slice<<Swords>>({ key = "swords", default = { owned = {} } })
    local pay = coins.operation({
        name = "Coins.pay",
        run = function(data, amount: number): (Coins?, string?)
            if data.balance < amount then
                return nil, "NotEnough"
            end
            data.balance -= amount
            return data, nil
        end,
    })
    local earn = coins.operation({
        name = "Coins.earn",
        run = function(data, amount: number)
            data.balance += amount
            return data, nil
        end,
    })
    local give = swords.operation({
        name = "Swords.give",
        run = function(data, sword: { id: string }): (Swords?, string?)
            if not data.owned[sword.id] then
                return nil, "NotOwned"
            end
            data.owned[sword.id] = nil
            return data, nil
        end,
    })
    local take = swords.operation({
        name = "Swords.take",
        run = function(data, sword: { id: string })
            data.owned[sword.id] = true
            return data, nil
        end,
    })

    -- By user id: both players of a window point to it.
    local windows: { [number]: Window } = {}

    local function close(window: Window)
        for _, userId in window.players do
            windows[userId] = nil
        end
    end

    local function open(a: number, b: number): boolean
        if a == b or windows[a] ~= nil or windows[b] ~= nil then
            return false
        end
        local window: Window = {
            players = { a, b },
            offers = { [a] = { swords = {}, coins = 0 }, [b] = { swords = {}, coins = 0 } },
            accepted = {},
        }
        windows[a], windows[b] = window, window
        return true
    end

    -- A new offer withdraws both acceptances: nobody accepts what they have not seen.
    local function offer(userId: number, offered: Offer): boolean
        local window = windows[userId]
        if window == nil or window.trade ~= nil then
            return false
        end
        window.offers[userId] = offered
        window.accepted = {}
        return true
    end

    -- The second acceptance starts the trade. Never yields.
    local function accept(userId: number): Kura.Pending<nil>?
        local window = windows[userId]
        if window == nil or window.trade ~= nil then
            return nil
        end
        window.accepted[userId] = true
        local a, b = window.players[1], window.players[2]
        if not (window.accepted[a] and window.accepted[b]) then
            return nil
        end
        local steps: { Kura.OperationStep } = {}
        for _, side in { { a, b }, { b, a } } do
            local from, to = side[1], side[2]
            local given = window.offers[from]
            for _, swordId in given.swords do
                table.insert(steps, transactions.step(from, give, { id = swordId }))
                table.insert(steps, transactions.step(to, take, { id = swordId }))
            end
            if given.coins > 0 then
                table.insert(steps, transactions.step(from, pay, given.coins))
                table.insert(steps, transactions.step(to, earn, given.coins))
            end
        end
        -- Every step happens in both records, or none does. A refusal (a sword sold meanwhile,
        -- not enough coins) settles at once as "failed", with nothing written.
        local trade = transactions.transact(steps)
        window.trade = trade
        trade.settled(function()
            close(window)
        end)
        return trade
    end

    local function cancel(userId: number)
        local window = windows[userId]
        if window ~= nil and window.trade == nil then
            close(window)
        end
    end
    -- A player who leaves cancels the window; a trade already started finishes without them.
    store.signals.released.connect(function(id)
        if type(id) == "number" then
            cancel(id)
        end
    end)

    return {
        open = open,
        offer = offer,
        accept = accept,
        cancel = cancel,
        -- For the button: greyed while a trade still reserves this player's coins or swords.
        canTrade = function(userId: number): boolean
            return windows[userId] == nil and not transactions.busy(userId)
        end,
        coins = coins,
        swords = swords,
        earn = earn,
        take = take,
    }
end
