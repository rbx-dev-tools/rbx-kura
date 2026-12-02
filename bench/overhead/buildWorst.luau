-- The worst case: every module on, every bound full. It starts from the record the typical hour
-- wrote (`playHour`), so the core's fields are the library's own, and replaces each zone by one at its bound
-- with entries of the stored shape the module's types give: 500 purchase ids, a full outbox and
-- inbox, 100 pending orders of the largest size allowed, 500 done and 50 refused, a hold, a
-- prepared transaction of four participants with 20 outcomes, slots, and the zones no bound limits
-- at the counts `OverheadFormat` states. Arguments of gifts are those of the hour (`{ amount }`):
-- the inbox bounds the count of its entries, not their size. Pure.
local DropTypes = require("../../src/modules/drops/DropTypes")
local GiftTypes = require("../../src/modules/gifts/GiftTypes")
local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local OrdersFormat = require("../../src/modules/orders/OrdersFormat")
local OrdersTypes = require("../../src/modules/orders/OrdersTypes")
local OverheadFormat = require("./OverheadFormat")
local ReceiptFormat = require("../../src/modules/receipts/ReceiptFormat")
local RecordTypes = require("../../src/core/record/RecordTypes")
local RecordsFormat = require("../../src/core/records/RecordsFormat")
local RecordsTypes = require("../../src/core/records/RecordsTypes")
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local asTable = require("../../src/libraries/asTable")

local NOW = 1_800_003_600

-- "player/u<ten digits>": a record of another player.
local function playerRecord(n: number): string
    return string.format("player/u%d", 2_000_000_000 + n)
end

local function delivery(from: string, to: string, seq: number): InboxTypes.Delivery
    local amount = OverheadFormat.GIFT_AMOUNT
    return {
        from = from,
        to = to,
        seq = seq,
        operation = "Coins.earn",
        args = { amount = amount },
        amounts = { coins = amount },
    }
end

-- An order as a tool sends it, its note grown until the stored order takes the most bytes an
-- order may take.
local function largestOrder(seq: number, encode: (value: unknown) -> string): OrdersTypes.SupportOrder
    local order: OrdersTypes.SupportOrder =
        { kind = "apply", by = "support", operation = "Coins.earn", args = { amount = 500 }, note = "", seq = seq }
    order.note = string.rep("x", OrdersFormat.ORDER_MAX_BYTES - #encode(order))
    return order
end

local function buildWorst(typical: unknown, encode: (value: unknown) -> string): { [unknown]: unknown }
    local record: { [unknown]: unknown } = table.clone(asTable(typical) or {})
    local meta: { [unknown]: unknown } = table.clone(asTable(record.meta) or {})
    record.meta = meta
    local self = string.format("player/u%d", OverheadFormat.PLAYER)

    meta.versions = { coins = 3 }
    meta.serializers = { coins = 1 }
    local release: RecordTypes.ReleaseRequest =
        { target = `{OverheadFormat.JOB}#1`, targetEpoch = 1, by = `{OverheadFormat.OTHER_JOB}#1` }
    meta.release = release

    local receipts: { [string]: number } = {}
    for n = 1, ReceiptFormat.RECEIPTS_KEPT do
        receipts[string.format(`%0{OverheadFormat.PURCHASE_ID_LENGTH}x`, 1000 + n)] = n
    end
    meta[ReceiptFormat.ZONE] = receipts

    local sent: { [string]: number }, applied: { [string]: number } = {}, {}
    for n = 1, OverheadFormat.PARTNERS do
        sent[playerRecord(n)] = 100
        applied[playerRecord(n)] = 100
    end
    meta[InboxFormat.ZONE_SENT], meta[InboxFormat.ZONE_APPLIED] = sent, applied
    local outbox: { [string]: InboxTypes.Delivery } = {}
    for n = 1, InboxFormat.OUTBOX_MAX_ENTRIES do
        outbox[`{playerRecord(n)}#101`] = delivery(self, playerRecord(n), 101)
    end
    meta[InboxFormat.ZONE_OUTBOX] = outbox
    -- The inbox full, 10 entries of each of 10 senders; as many parked, the quota of one inbox.
    local inbox: { [string]: InboxTypes.Delivery }, parked: { [string]: InboxTypes.Delivery } = {}, {}
    local senders = InboxFormat.INBOX_MAX_ENTRIES // InboxFormat.INBOX_MAX_PER_SENDER
    for sender = 1, senders do
        for seq = 101, 100 + InboxFormat.INBOX_MAX_PER_SENDER do
            inbox[`{playerRecord(sender)}#{seq}`] = delivery(playerRecord(sender), self, seq)
            parked[`{playerRecord(senders + sender)}#{seq}`] = delivery(playerRecord(senders + sender), self, seq)
        end
    end
    meta[InboxFormat.ZONE_INBOX], meta[InboxFormat.ZONE_PARKED] = inbox, parked

    local orders: { [string]: OrdersTypes.SupportOrder } = {}
    for n = 1, OrdersFormat.ORDERS_MAX_PENDING do
        orders[string.format(OverheadFormat.WORST_ORDER_ID, n)] = largestOrder(n, encode)
    end
    meta[OrdersFormat.ZONE_ORDERS] = orders
    local done: { [string]: number } = {}
    for n = 1, OrdersFormat.DONE_KEPT do
        done[string.format(OverheadFormat.WORST_ORDER_ID, 1000 + n)] = n
    end
    meta[OrdersFormat.ZONE_DONE] = done
    local refused: { [string]: OrdersTypes.RefusedOrder } = {}
    for n = 1, OrdersFormat.REFUSED_KEPT do
        refused[string.format(OverheadFormat.WORST_ORDER_ID, 2000 + n)] =
            { order = largestOrder(n, encode), reason = "Refused", number = n }
    end
    meta[OrdersFormat.ZONE_REFUSED] = refused
    local hold: OrdersTypes.Hold =
        { order = string.format(OverheadFormat.WORST_ORDER_ID, 3000), by = "support", note = "chargeback under review" }
    meta[OrdersFormat.ZONE_HOLD] = hold

    local participants: { string } = { self }
    for n = 1, TransactionFormat.MAX_PARTICIPANTS - 1 do
        table.insert(participants, playerRecord(n))
    end
    local pending: TransactionTypes.Prepared = {
        id = `{OverheadFormat.JOB}.1`,
        participants = participants,
        steps = { { operation = "Coins.give", args = { amount = 50 } } },
        slices = { "coins" },
        by = `{OverheadFormat.JOB}#1`,
        at = NOW,
    }
    local resolved: { [string]: TransactionTypes.Recorded } = {}
    for n = 1, TransactionFormat.OUTCOMES_KEPT do
        resolved[`{OverheadFormat.JOB}.{100 + n}`] = { outcome = "applied", n = 100 + n }
    end
    local tx: TransactionTypes.Zone = { pending = pending, resolved = resolved, count = 120 }
    meta[TransactionFormat.ZONE] = tx

    local markers: { [string]: number } = {}
    for n = 1, OverheadFormat.MARKERS do
        markers[OverheadFormat.MARKER_NAME .. n] = NOW
    end
    meta.markers = markers
    local intents: { [string]: GiftTypes.Intent } = {}
    for n = 1, OverheadFormat.GIFT_PRODUCTS do
        intents[tostring(OverheadFormat.PRODUCT + n)] = { to = OverheadFormat.FRIEND }
    end
    meta.giftIntents = intents
    local passes: { [string]: boolean } = {}
    for n = 1, OverheadFormat.PASSES do
        passes[tostring(OverheadFormat.PRODUCT + n)] = true
    end
    meta.passes = passes
    local ground: { [string]: DropTypes.Grounded } = {}
    for n = 1, OverheadFormat.GROUND do
        ground[string.format("sword-%08x", n)] =
            { kind = "Swords.drop", args = { id = string.format("sword-%08x", n) } }
    end
    meta.ground = ground
    local index: RecordsTypes.Index = {}
    for n = 1, RecordsFormat.DEFAULT_MAX_SLOTS do
        index[string.format("u%d.s%d", OverheadFormat.PLAYER, n)] = { state = "ready", order = n }
    end
    meta[RecordsFormat.INDEX_ZONE] = index
    return record
end

return buildWorst
