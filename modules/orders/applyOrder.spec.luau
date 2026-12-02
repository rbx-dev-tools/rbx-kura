-- What the owner does with each kind of order (design 33.1): a hold stops value moving out of the
-- record and nothing else, until a lift; a refund takes back a purchase the record granted, once;
-- an order the owner cannot apply is kept with its reason for a tool.
local KuraTypes = require("../../src/KuraTypes")
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local ReceiptFormat = require("../receipts/ReceiptFormat")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransferTypes = require("../../bench/transfers/TransferTypes")
local awaitOn = require("../../bench/transfers/awaitOn")
local namedOperation = require("../../bench/transfers/namedOperation")
local placeRequest = require("../../bench/transfers/placeRequest")
local readBalance = require("../../bench/transfers/readBalance")
local runOnStage = require("../../bench/transfers/runOnStage")
local startPair = require("../../bench/transfers/startPair")

local function place(
    stage: TransferTypes.Stage,
    node: TransferTypes.Node,
    request: OrdersTypes.OrderRequest,
    orderId: string
): KuraTypes.Result<nil>?
    return awaitOn(stage, node, 10, function(): KuraTypes.Result<nil>
        return placeRequest(node.orders, 1001, request, orderId)
    end)
end

local function list(stage: TransferTypes.Stage, node: TransferTypes.Node): OrdersTypes.OrdersView
    local listed = awaitOn(stage, node, 10, function(): KuraTypes.Result<OrdersTypes.OrdersView>
        return node.orders.listAsync(1001)
    end)
    assert(listed ~= nil and listed.ok, "the list failed")
    return listed.value
end

local function reasonOf(moved: KuraTypes.Moved): string
    return if moved.ok then "ok" else moved.reason or "none"
end

return function(spec: SpecTypes.Spec)
    spec.test("a refund reads the zone the receipts module writes", function(expect)
        expect.equal(OrdersFormat.RECEIPT_GRANTS, ReceiptFormat.ZONE)
    end)

    spec.test("a hold stops value moving out until a lift, and nothing else", function(expect)
        runOnStage(71, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            startPair(stage, a, nil)
            local hold: OrdersTypes.OrderRequest = { kind = "hold", by = "support", note = "chargeback" }
            expect.equal(place(stage, b, hold, "hold-1"), { ok = true, value = nil })
            stage.sleep(11)
            expect.equal(a.core.canMoveValue(1001), false, "held")
            local gift = a.core.apply(1001, "Coins.giveGift", { id = "g1", amount = 10 })
            expect.equal(reasonOf(gift), "OnHold", "no value leaves the record")
            expect.equal(reasonOf(a.core.apply(1001, "Coins.mint", 5)), "ok", "the game goes on")
            stage.sleep(11)
            local held = list(stage, b).hold
            expect.equal(held, { order = "hold-1", by = "support", note = "chargeback" }, "in the key after a save")

            local take: OrdersTypes.OrderRequest =
                { kind = "apply", by = "support", operation = "Coins.giveGift", args = { id = "o1", amount = 20 } }
            expect.equal(place(stage, b, take, "take-1"), { ok = true, value = nil })
            local lift: OrdersTypes.OrderRequest = { kind = "lift", by = "support" }
            expect.equal(place(stage, b, lift, "lift-1"), { ok = true, value = nil })
            stage.sleep(11)
            expect.equal(readBalance(a, 1001), 85, "support's own order went through the hold")
            expect.equal(a.core.canMoveValue(1001), true, "lifted")
            expect.equal(reasonOf(a.core.apply(1001, "Coins.giveGift", { id = "g2", amount = 10 })), "ok")
            stage.sleep(11)
            local view = list(stage, b)
            expect.equal(view.hold, nil)
            expect.equal(view.pending, {})
        end)
    end)

    spec.test("a refund takes back a granted purchase once, and records one never granted", function(expect)
        runOnStage(72, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            startPair(stage, a, nil)
            -- What the receipts module keeps of a grant: the purchase id.
            a.core.host.setZone(a.sessions[1001], "receipts", { ["purchase-1"] = 1 })
            local function refund(purchase: string): KuraTypes.Result<nil>?
                return awaitOn(stage, b, 10, function(): KuraTypes.Result<nil>
                    return b.orders.refundAsync(
                        1001,
                        purchase,
                        namedOperation("Coins.giveGift"),
                        { id = purchase, amount = 30 },
                        { by = "refunds" }
                    )
                end)
            end
            expect.equal(refund("purchase-1"), { ok = true, value = nil })
            expect.equal(refund("purchase-1"), { ok = false, reason = "Duplicate", detail = "AlreadyThere" })
            expect.equal(refund("purchase-2"), { ok = true, value = nil })
            stage.sleep(11)
            expect.equal(readBalance(a, 1001), 70, "taken back once")
            stage.sleep(11)
            local view = list(stage, b)
            expect.equal(view.pending, {})
            local refused = view.refused["refund/purchase-2"]
            assert(refused ~= nil, "the refund of a purchase never granted is kept")
            expect.equal(refused.reason, "NotGranted")
            expect.equal(view.refused["refund/purchase-1"], nil)
            expect.equal(refund("purchase-1"), { ok = false, reason = "Duplicate", detail = "AlreadyDone" })
        end)
    end)

    spec.test("an order the owner cannot apply is kept with its reason and never tried again", function(expect)
        runOnStage(73, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            startPair(stage, a, nil)
            local unknown: OrdersTypes.OrderRequest = { kind = "apply", by = "support", operation = "Coins.melt" }
            local refusing: OrdersTypes.OrderRequest =
                { kind = "apply", by = "support", operation = "Coins.giveGift", args = { id = "big", amount = 1000 } }
            local fine: OrdersTypes.OrderRequest =
                { kind = "apply", by = "support", operation = "Coins.mint", args = 1 }
            expect.equal(place(stage, b, unknown, "o1"), { ok = true, value = nil })
            expect.equal(place(stage, b, refusing, "o2"), { ok = true, value = nil })
            expect.equal(place(stage, b, fine, "o3"), { ok = true, value = nil })
            stage.sleep(22)
            expect.equal(readBalance(a, 1001), 101, "the refused ones block nothing after them")
            local view = list(stage, b)
            expect.equal(view.pending, {})
            local first, second = view.refused.o1, view.refused.o2
            assert(first ~= nil and second ~= nil, "both refused orders are kept")
            expect.equal(first.reason, "UnknownOperation")
            expect.equal(second.reason, "Refused")
            expect.equal(second.kind, "apply")
            expect.equal(second.by, "support")
            expect.equal(second.operation, "Coins.giveGift", "a summary of what was asked, never its arguments")
        end)
    end)
end
