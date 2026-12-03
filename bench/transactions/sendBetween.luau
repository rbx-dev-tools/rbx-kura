-- `from` gives an item and coins to `to` through the inbox (T3), from the instance that holds
-- `from` on this server: the instance of the worlds for a world on a server made with `split`,
-- the instance of the players otherwise. The target may be held by the other instance of the
-- server, or by nobody: the entry goes into its key. Does not yield. False when every leg was
-- refused at once.
--
-- Naive: what a game writes by hand between two instances when it has no inbox: the debit on the
-- source and a confirmed save, then the credit on the target, held by the other instance of this
-- server, and a confirmed save. A crash in between destroys what the debit took; the scenario
-- must catch it.
local InboxTypes = require("../../modules/inbox/InboxTypes")
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local TransferTypes = require("../transfers/TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local saveConfirmed = require("./saveConfirmed")

type Leg = { transfer: InboxTypes.Transfer, debit: string, credit: string, args: unknown }

-- The core, the inbox and the transfers of the instance that holds `id` on this server.
local function sideOf(
    node: TradeTypes.Node,
    id: KuraTypes.Id
): (TransferTypes.Core, InboxTypes.Inbox, InboxTypes.Transfer, InboxTypes.Transfer)
    local split = node.split
    if type(id) == "string" and split ~= nil then
        return split.core, split.inbox, split.hand, split.gift
    end
    local base = node.base
    return base.core, base.inbox, base.hand, base.gift
end

local function sendBetween(
    world: WorldTypes.World,
    node: TradeTypes.Node,
    from: KuraTypes.Id,
    to: KuraTypes.Id,
    item: string?,
    amount: number
): boolean
    local source, inbox, hand, gift = sideOf(node, from)
    local target = sideOf(node, to)
    local legs: { Leg } = {}
    if item ~= nil then
        table.insert(legs, { transfer = hand, debit = "Bag.give", credit = "Bag.receive", args = { id = item } })
    end
    if amount > 0 then
        local args = { id = world.nextId("gift"), amount = amount }
        table.insert(legs, { transfer = gift, debit = "Coins.giveGift", credit = "Coins.receiveGift", args = args })
    end
    -- Counted with what the servers count, for the summary of a sweep.
    local counters = node.base.core.counters
    counters["worlds.sent"] = (counters["worlds.sent"] or 0) + #legs
    if node.library == "ours" then
        local sent = false
        for _, leg in legs do
            sent = inbox.send(from, to, leg.transfer, leg.args).status() ~= "failed" or sent
        end
        return sent
    end
    local held = source.host.sessionOf(source.host.recordOf(from))
    if held == nil then
        return false
    end
    local session: KuraTypes.Session = held
    node.server.spawn(function()
        for _, leg in legs do
            if source.apply(from, leg.debit, leg.args).ok and saveConfirmed(source, session) then
                local credited = target.host.sessionOf(target.host.recordOf(to))
                if credited ~= nil and target.apply(to, leg.credit, leg.args).ok then
                    saveConfirmed(target, credited)
                end
            end
        end
    end)
    return true
end

return sendBetween
