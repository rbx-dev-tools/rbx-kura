-- The coins of the test game: the slice, its total, and the operations of a gift.
-- `Coins.receiveBonus` is declared only when `withBonus` is true: a server without it stands for
-- a build that does not know the credit of an entry it receives, which must then be parked.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinTypes = require("../standin/StandinTypes")
local TransferGameTypes = require("./TransferGameTypes")
local shaped = require("./shaped")

type Coins = TransferGameTypes.Coins
type GiftArgs = TransferGameTypes.GiftArgs

export type Declared = { gift: InboxTypes.Transfer, bonus: InboxTypes.Transfer }

local DEFAULT: Coins = { balance = 0, minted = 0, sent = {}, received = {} }
local ARGS: GiftArgs = { id = "", amount = 0 }

local function give(data: unknown, args: unknown): (unknown, unknown)
    local coins, gift = shaped(DEFAULT, data), shaped(ARGS, args)
    if gift.amount <= 0 or coins.balance < gift.amount or coins.sent[gift.id] ~= nil then
        return nil, "NotEnough"
    end
    local sent = table.clone(coins.sent)
    sent[gift.id] = gift.amount
    local new: Coins = {
        balance = coins.balance - gift.amount,
        minted = coins.minted,
        sent = sent,
        received = coins.received,
    }
    return new, nil
end

local function receive(data: unknown, args: unknown): (unknown, unknown)
    local coins, gift = shaped(DEFAULT, data), shaped(ARGS, args)
    local received = table.clone(coins.received)
    -- Added, never set: a gift credited twice shows as twice its amount.
    received[gift.id] = (received[gift.id] or 0) + gift.amount
    local new: Coins = {
        balance = coins.balance + gift.amount,
        minted = coins.minted,
        sent = coins.sent,
        received = received,
    }
    return new, nil
end

local function mint(data: unknown, args: unknown): (unknown, unknown)
    local coins, amount = shaped(DEFAULT, data), shaped(0, args)
    local new: Coins = {
        balance = coins.balance + amount,
        minted = coins.minted + amount,
        sent = coins.sent,
        received = coins.received,
    }
    return new, nil
end

local function declareCoins(standin: StandinTypes.Standin, inbox: InboxTypes.Inbox, withBonus: boolean): Declared
    standin.slice({
        key = "coins",
        default = DEFAULT,
        totals = {
            coins = function(data: unknown): number
                return shaped(DEFAULT, data).balance
            end,
        },
    })
    standin.operation({ name = "Coins.mint", slice = "coins", run = mint })
    local giveGift = standin.operation({ name = "Coins.giveGift", slice = "coins", run = give })
    local receiveGift = standin.operation({ name = "Coins.receiveGift", slice = "coins", run = receive })
    if withBonus then
        standin.operation({ name = "Coins.receiveBonus", slice = "coins", run = receive })
    end
    return {
        gift = inbox.transfer({ name = "Coins.gift", debit = giveGift, credit = receiveGift }),
        bonus = inbox.transfer({ name = "Coins.bonus", debit = giveGift, credit = { name = "Coins.receiveBonus" } }),
    }
end

return declareCoins
