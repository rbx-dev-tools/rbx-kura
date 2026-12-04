-- Recipes page: a new player's join credits the player who invited them, online or not.
local Kura = require("../../../../src")
local Orders = require("../../../../modules/orders")

--- page
return function(store: Kura.Store, coins: Kura.Slice<{ balance: number }>)
    local creditReferral = coins.operation({
        name = "Referral.credit",
        run = function(data)
            data.balance += 50 -- a reward creates coins: no other record paid them
            return data, nil
        end,
    })
    local orders = Orders.create(store) -- before the first load
    -- Yields. Call it when `newUserId` joins for the first time, with the id of whoever invited them.
    return function(referrerId: number, newUserId: number): string
        -- One order per new player: its id makes a retry or a second join safe, and its sender
        -- is its own, so a popular referrer never fills the 10 orders one sender may leave.
        local placed =
            orders.applyAsync(referrerId, "invite-" .. newUserId, creditReferral, nil, { by = "invite-" .. newUserId })
        if not placed.ok and placed.reason ~= "Duplicate" then
            return `Not credited: {placed.reason}. Try again with the same call.`
        end
        return "Credited: at the referrer's next load, or their server's next save."
    end
end
