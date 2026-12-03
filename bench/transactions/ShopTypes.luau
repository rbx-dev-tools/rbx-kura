-- Types of the scenario of a purchase that acts on a world (`worldPurchase`, docs/modules/receipts.md,
-- "A purchase that acts on a world"): the receipt credits a voucher in the buyer's record, and a
-- trade across the players' and the worlds' instances spends it on its world.
local KuraTypes = require("../../src/KuraTypes")
local ReceiptTypes = require("../../modules/receipts/ReceiptTypes")

-- The buyer's side. `held` maps the purchase id of each voucher not spent yet to its world; `aim`
-- is the world the next purchase is for, saved before the prompt.
export type Vouchers = { aim: string, held: { [string]: string } }

-- The world's side. `times` counts, by purchase id, how many times a voucher was applied (more than
-- one is a purchase applied twice); `by` names the redemption that applied it last.
export type Boosts = { level: number, times: { [string]: number }, by: { [string]: string } }

export type AimArgs = { world: string }
export type CreditArgs = { id: string }
export type SpendArgs = { id: string, world: string }
export type BoostArgs = { id: string, by: string }

-- One purchase as Roblox sees it: the receipt it presents until a server answers PurchaseGranted.
-- `granted` is true once a server told Roblox so; from then on the purchase must reach its world.
export type Purchase = {
    receipt: ReceiptTypes.ReceiptInfo,
    granted: boolean,
    presented: number,
}

-- One trade a server started to spend the vouchers of one buyer on one world.
export type Redemption = {
    id: string,
    purchases: { string },
    world: string,
    pending: KuraTypes.Pending<nil>,
}

export type Shop = {
    purchases: { Purchase },
    redemptions: { Redemption },
}

return nil
