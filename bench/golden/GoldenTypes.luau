-- The types of the golden records (requirement A35): full keys a build of a version wrote, which
-- every later build must load with nothing lost.
local InboxTypes = require("../../modules/inbox/InboxTypes")
local KuraTypes = require("../../src/KuraTypes")
local OrdersTypes = require("../../modules/orders/OrdersTypes")
local ReceiptTypes = require("../../modules/receipts/ReceiptTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")

-- One key as the data store held it: its store, its key, and its value (data, format and meta),
-- buffers as `{ "$buffer": "<base64>" }` (`encodeSnapshot`).
export type Key = { store: string, key: string, value: unknown }

-- A value a load of the record must give: every field written must be there with its value; a
-- field a later default adds is allowed (`findLost`). `slice` names a slice of the golden build,
-- or what a module reads of the record (`readGolden`).
export type Read = { id: string, slice: string, value: unknown }

-- One golden case: a name, what it holds, the keys, and the reads.
export type Case = {
    name: string,
    about: string,
    keys: { Key },
    reads: { Read },
}

-- The slices of the golden build (`declareGolden`).
export type Coins = { balance: number }
export type Bag = { owned: { [string]: boolean }, items: { string } }
export type Settings = { music: boolean, volume: number }
export type Level = { level: number }
export type Badge = { stars: number, image: string }
-- The argument of the operations on coins, which the modules run.
export type Amount = { amount: number }

-- The golden build on one server (`declareGolden`).
export type Golden = {
    services: ServiceTypes.Services,
    store: KuraTypes.Store,
    coins: KuraTypes.Slice<Coins>,
    bag: KuraTypes.Slice<Bag>,
    settings: KuraTypes.Slice<Settings>,
    badge: KuraTypes.Slice<Badge>,
    -- The level as this build declares it, or as the build before its migration did (`legacy`).
    level: KuraTypes.Slice<Level>?,
    legacyLevel: KuraTypes.Slice<number>?,
    -- The modules, on the same store (design 38.5), and the operations they run on coins.
    earn: KuraTypes.Operation<Amount, nil, Coins>,
    give: KuraTypes.Operation<Amount, string?, Coins>,
    transactions: TransactionTypes.Transactions,
    receipts: ReceiptTypes.Receipts,
    inbox: InboxTypes.Inbox,
    orders: OrdersTypes.Orders,
    -- Coins given from one record to another through the inbox.
    gift: InboxTypes.Transfer,
}

return nil
