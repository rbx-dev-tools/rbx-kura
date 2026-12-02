-- Placing an order (design 33.1, write 3): a duplicate id is refused whether the order is pending
-- or done, the quotas hold, and what can never be stored is refused before any request.
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransferTypes = require("../../../bench/transfers/TransferTypes")
local awaitOn = require("../../../bench/transfers/awaitOn")
local findStored = require("../../../bench/transfers/findStored")
local placeRequest = require("../../../bench/transfers/placeRequest")
local readBalance = require("../../../bench/transfers/readBalance")
local runOnStage = require("../../../bench/transfers/runOnStage")

local function give(amount: number, by: string): OrdersTypes.OrderRequest
    return { kind = "apply", by = by, operation = "Coins.mint", args = amount }
end

local function place(
    stage: TransferTypes.Stage,
    node: TransferTypes.Node,
    request: OrdersTypes.OrderRequest,
    orderId: string
): PlayerDataTypes.Result<nil>?
    return awaitOn(stage, node, 10, function(): PlayerDataTypes.Result<nil>
        return placeRequest(node.orders, 1002, request, orderId)
    end)
end

local function reasonOf(result: PlayerDataTypes.Result<nil>?): string
    if result == nil then
        return "no answer"
    end
    return if result.ok then "ok" else result.reason
end

return function(spec: SpecTypes.Spec)
    spec.test("a duplicate id is refused, pending or done, and applies once", function(expect)
        runOnStage(61, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            expect.equal(reasonOf(place(stage, a, give(10, "support"), "ticket-9")), "ok")
            local again = place(stage, a, give(10, "support"), "ticket-9")
            expect.equal(
                again,
                { ok = false, reason = "Duplicate", detail = "AlreadyThere" },
                "a retry counts as placed"
            )
            stage.join(b, 1002)
            expect.truthy(stage.joined(b, 1002, 30), "the record loads")
            stage.sleep(11)
            local late = place(stage, a, give(10, "support"), "ticket-9")
            expect.equal(late, { ok = false, reason = "Duplicate", detail = "AlreadyDone" }, "done, out of the zone")
            stage.sleep(11)
            expect.equal(readBalance(b, 1002), 10, "once")
        end)
    end)

    spec.test("the quotas of the record and of a sender hold", function(expect)
        runOnStage(62, function(stage)
            local a = stage.node("A", { orders = { maxPending = 3, maxPerSender = 2 } })
            expect.equal(reasonOf(place(stage, a, give(1, "events"), "e1")), "ok")
            expect.equal(reasonOf(place(stage, a, give(1, "events"), "e2")), "ok")
            expect.equal(reasonOf(place(stage, a, give(1, "events"), "e3")), "TooMany", "per sender")
            expect.equal(reasonOf(place(stage, a, give(1, "support"), "s1")), "ok")
            expect.equal(reasonOf(place(stage, a, give(1, "codes"), "c1")), "TooMany", "per record")
            local stored = findStored(stage.world, "player/u1002")
            assert(stored ~= nil, "no record")
            expect.equal(stored.record.meta.owner, { epoch = 0, renewCount = 0 }, "nobody's, never a sign of life")
        end)
    end)

    spec.test("what can never be stored is refused before any request", function(expect)
        runOnStage(63, function(stage)
            local a = stage.node("A", { orders = { maxBytes = 200 } })
            expect.equal(reasonOf(place(stage, a, { kind = "apply", by = "support" }, "x1")), "Invalid")
            expect.equal(reasonOf(place(stage, a, give(1, ""), "x2")), "Invalid")
            expect.equal(reasonOf(place(stage, a, give(1, "support"), "")), "Invalid")
            local huge: OrdersTypes.OrderRequest =
                { kind = "apply", by = "support", operation = "Coins.mint", args = string.rep("x", 300) }
            expect.equal(reasonOf(place(stage, a, huge, "x3")), "TooLarge")
            local broken: OrdersTypes.OrderRequest =
                { kind = "apply", by = "support", operation = "Coins.mint", args = math.huge }
            expect.equal(reasonOf(place(stage, a, broken, "x4")), "Invalid")
            expect.equal(findStored(stage.world, "player/u1002"), nil, "no request was made")
        end)
    end)
end
