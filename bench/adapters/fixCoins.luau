-- What an admin repairing a corrupt profile of the test game writes back (I4): the coins the
-- profile's own records add up to, from what it earned, bought, was refunded, received, sent and
-- deposited. Changes `data`, the game's slice of the quarantine copy, in place; a record that is
-- not a number counts as nothing.
local GameFormat = require("../game/GameFormat")
local asTable = require("../../src/libraries/asTable")

local function sum(value: unknown): number
    local total = 0
    local amounts = asTable(value)
    if amounts == nil then
        return 0
    end
    for _, amount in amounts do
        if type(amount) == "number" then
            total += amount
        end
    end
    return total
end

local function fixCoins(data: { [unknown]: unknown })
    local earned = if type(data.earned) == "number" then data.earned else 0
    data.coins = GameFormat.EARN_COINS * earned
        + GameFormat.PRODUCT_COINS * (sum(data.purchases) - sum(data.refunds))
        + sum(data.received)
        - sum(data.sent)
        - sum(data.deposits)
end

return fixCoins
