-- The buyer's side of a purchase that acts on a world, declared on the players' instance:
--
--   Voucher.aim     the world the next purchase is for, saved before the prompt opens.
--   Voucher.credit  the grant of the receipt: a voucher for the aimed world, keyed by the purchase
--                   id, and nothing else. Never refuses: the player has paid.
--   Voucher.spend   removes the voucher of a purchase for a world; refuses one not held. The step
--                   on the buyer of the trade that applies it.
--   Voucher.adopt   sets the slice to a whole value: what the naive transaction writes with.
--
-- Returns the credit, for the receipts module.
local KuraTypes = require("../../src/KuraTypes")
local ShopTypes = require("./ShopTypes")
local TransferTypes = require("../transfers/TransferTypes")
local shaped = require("../transfers/shaped")

local DEFAULT: ShopTypes.Vouchers = { aim = "", held = {} }
local AIM: ShopTypes.AimArgs = { world = "" }
local CREDIT: ShopTypes.CreditArgs = { id = "" }
local SPEND: ShopTypes.SpendArgs = { id = "", world = "" }

local function aim(data: unknown, args: unknown): (unknown, unknown)
    local vouchers = shaped(DEFAULT, data)
    return { aim = shaped(AIM, args).world, held = vouchers.held }, nil
end

local function credit(data: unknown, args: unknown): (unknown, unknown)
    local vouchers, id = shaped(DEFAULT, data), shaped(CREDIT, args).id
    local held = table.clone(vouchers.held)
    if held[id] == nil then
        held[id] = vouchers.aim
    end
    return { aim = vouchers.aim, held = held }, nil
end

local function spend(data: unknown, args: unknown): (unknown, unknown)
    local vouchers, given = shaped(DEFAULT, data), shaped(SPEND, args)
    if vouchers.held[given.id] ~= given.world then
        return nil, "NoVoucher"
    end
    local held = table.clone(vouchers.held)
    held[given.id] = nil
    return { aim = vouchers.aim, held = held }, nil
end

local function adopt(_: unknown, args: unknown): (unknown, unknown)
    return args, nil
end

local function declareVouchers(core: TransferTypes.Core): KuraTypes.Operation<unknown, unknown>
    core.slice({ key = "vouchers", default = DEFAULT })
    core.operation({ name = "Voucher.aim", slice = "vouchers", run = aim })
    core.operation({ name = "Voucher.spend", slice = "vouchers", run = spend })
    core.operation({ name = "Voucher.adopt", slice = "vouchers", run = adopt })
    return core.operation({ name = "Voucher.credit", slice = "vouchers", run = credit })
end

return declareVouchers
