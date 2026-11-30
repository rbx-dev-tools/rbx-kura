-- Coins across the stored records (requirements T1, T3): every gift whose debit is durable is
-- credited exactly once, or still on its way, and no credit is durable without its debit.
--
--   T1  a gift is in a `received` and in no `sent`
--   T3  a gift was credited for more than its amount, is credited and still on its way, or has a
--       durable debit, no credit and nothing on its way (value destroyed)
local TransferGameTypes = require("./TransferGameTypes")
local TransferTypes = require("./TransferTypes")
local shaped = require("./shaped")

local SAMPLE: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }
local ARGS: TransferGameTypes.GiftArgs = { id = "", amount = 0 }

local function checkCoins(
    stored: { TransferTypes.Stored },
    transit: { [string]: TransferTypes.InTransit },
    violations: { TransferTypes.Violation }
)
    local sent: { [string]: number } = {}
    local received: { [string]: number } = {}
    for _, one in stored do
        local data = one.record.data.coins
        if data ~= nil then
            local coins = shaped(SAMPLE, data)
            local expected = coins.minted
            for gift, amount in coins.sent do
                expected -= amount
                sent[gift] = amount
            end
            for gift, amount in coins.received do
                expected += amount
                received[gift] = (received[gift] or 0) + amount
            end
            if coins.balance ~= expected then
                table.insert(violations, {
                    id = "CHECK",
                    rule = "a stored profile does not add up from its own records",
                    detail = `{one.name}: balance {coins.balance}, its gifts and mints give {expected}`,
                })
            end
        end
    end
    local moving: { [string]: number } = {}
    for _, onWay in transit do
        local amount = onWay.entry.amounts.coins
        if amount ~= nil then
            local gift = shaped(ARGS, onWay.entry.args).id
            moving[gift] = (moving[gift] or 0) + amount
        end
    end

    for gift, amount in received do
        if sent[gift] == nil then
            table.insert(violations, {
                id = "T1",
                rule = "a credit is durable without its debit",
                detail = `{gift}: {amount} coins received, in no record as sent`,
            })
        end
    end
    for gift, amount in sent do
        local credited, onWay = received[gift] or 0, moving[gift] or 0
        if credited > amount then
            table.insert(violations, {
                id = "T3",
                rule = "a gift was credited more than once",
                detail = `{gift}: {amount} coins sent, {credited} received`,
            })
        elseif credited + onWay > amount then
            table.insert(violations, {
                id = "T3",
                rule = "a gift is credited and still on its way",
                detail = `{gift}: {amount} coins sent, {credited} received, {onWay} in transit`,
            })
        elseif credited + onWay < amount then
            table.insert(violations, {
                id = "T3",
                rule = "a gift was lost: its debit is durable, nothing is credited or on its way",
                detail = `{gift}: {amount} coins sent, {credited} received, {onWay} in transit`,
            })
        end
    end
end

return checkCoins
