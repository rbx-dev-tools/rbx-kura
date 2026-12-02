-- The delivery of an order (design 33.1): to a player who is away, to one held by another server,
-- and across a crash between the apply and the save. Each order is applied once, by the owner.
local OrdersFormat = require("./OrdersFormat")
local OrdersTypes = require("./OrdersTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransferTypes = require("../../../bench/transfers/TransferTypes")
local asTable = require("../../libraries/asTable")
local awaitOn = require("../../../bench/transfers/awaitOn")
local findStored = require("../../../bench/transfers/findStored")
local placeRequest = require("../../../bench/transfers/placeRequest")
local readBalance = require("../../../bench/transfers/readBalance")
local readNumbers = require("../../libraries/readNumbers")
local runOnStage = require("../../../bench/transfers/runOnStage")

local function give(amount: number): OrdersTypes.OrderRequest
    return { kind = "apply", by = "support", operation = "Coins.mint", args = amount, note = "ticket" }
end

local function place(
    stage: TransferTypes.Stage,
    node: TransferTypes.Node,
    userId: number,
    request: OrdersTypes.OrderRequest,
    orderId: string
): PlayerDataTypes.Result<nil>?
    return awaitOn(stage, node, 10, function(): PlayerDataTypes.Result<nil>
        return placeRequest(node.orders, userId, request, orderId)
    end)
end

-- The orders zone and the ids done, as the key holds them now.
local function storedZones(stage: TransferTypes.Stage, name: string): ({ [unknown]: unknown }, { [string]: number })
    local stored = findStored(stage.world, name)
    if stored == nil then
        return {}, {}
    end
    local zones = stored.record.zones
    return asTable(zones[OrdersFormat.ZONE_ORDERS]) or {}, readNumbers(zones[OrdersFormat.ZONE_DONE])
end

-- Waits until the balance of a held record reaches `target`, at most `timeout` seconds.
local function waitBalance(
    stage: TransferTypes.Stage,
    node: TransferTypes.Node,
    userId: number,
    target: number,
    timeout: number
)
    local waited = 0
    while readBalance(node, userId) ~= target and waited < timeout do
        stage.sleep(0.25)
        waited += 0.25
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("an order to a player who is away is applied once, at their next load", function(expect)
        runOnStage(51, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            local origins: { string } = {}
            b.signals.applied.connect(function(event: PlayerDataTypes.Applied)
                table.insert(origins, event.origin)
            end)
            local placed = place(stage, a, 1002, give(50), "ticket-1")
            expect.equal(placed, { ok = true, value = nil }, "no session, no lock")
            local pending, done = storedZones(stage, "player/u1002")
            expect.truthy(pending["ticket-1"] ~= nil, "the order is in the key")
            expect.equal(done, {})
            local listed = awaitOn(stage, a, 10, function(): PlayerDataTypes.Result<OrdersTypes.OrdersView>
                return a.orders.list(1002)
            end)
            assert(listed ~= nil and listed.ok, "the list failed")
            expect.truthy(listed.value.pending["ticket-1"] ~= nil, "a tool sees it pending")

            stage.join(b, 1002)
            expect.truthy(stage.joined(b, 1002, 30), "the record loads")
            expect.equal(readBalance(b, 1002), 50, "applied by the load")
            expect.equal(origins, { "order" }, "`applied` fires with the origin of an order")
            stage.sleep(11)
            pending, done = storedZones(stage, "player/u1002")
            expect.equal(pending, {}, "effect and removal were one write")
            expect.truthy(done["ticket-1"] ~= nil, "the id is kept among the done")
            stage.leave(b, 1002)
            stage.sleep(3)
            stage.join(b, 1002)
            expect.truthy(stage.joined(b, 1002, 30), "loads again")
            expect.equal(readBalance(b, 1002), 50, "never applied twice")
        end)
    end)

    spec.test("an order to a player held on another server is applied at that server's next renewal", function(expect)
        runOnStage(52, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            stage.join(b, 1002)
            expect.truthy(stage.joined(b, 1002, 30), "the record loads")
            local placed = place(stage, a, 1002, give(30), "event-reward-7")
            expect.equal(placed, { ok = true, value = nil })
            expect.equal(readBalance(b, 1002), 0, "nothing before the holder's renewal")
            waitBalance(stage, b, 1002, 30, 12)
            expect.equal(readBalance(b, 1002), 30, "applied after the renewal that read it")
            stage.sleep(11)
            local pending, done = storedZones(stage, "player/u1002")
            expect.equal(pending, {})
            expect.truthy(done["event-reward-7"] ~= nil)
            stage.sleep(11)
            expect.equal(readBalance(b, 1002), 30, "once")
        end)
    end)

    spec.test("a crash between the apply and the save neither applies twice nor loses the order", function(expect)
        runOnStage(53, function(stage)
            local a, b, c, d = stage.node("A"), stage.node("B"), stage.node("C"), stage.node("D")
            stage.join(b, 1002)
            expect.truthy(stage.joined(b, 1002, 30), "the record loads")
            expect.equal(place(stage, a, 1002, give(40), "compensation-3"), { ok = true, value = nil })
            waitBalance(stage, b, 1002, 40, 12)
            expect.equal(readBalance(b, 1002), 40, "applied in memory")
            b.server.crash()
            local pending, done = storedZones(stage, "player/u1002")
            expect.truthy(pending["compensation-3"] ~= nil, "the order is still in the key")
            expect.equal(done, {}, "and not done there")

            stage.join(c, 1002)
            expect.truthy(stage.joined(c, 1002, 90), "taken over once the lease ran out")
            expect.equal(readBalance(c, 1002), 40, "applied once, by the new owner")
            stage.sleep(11)
            pending, done = storedZones(stage, "player/u1002")
            expect.equal(pending, {})
            expect.truthy(done["compensation-3"] ~= nil)
            c.server.crash()

            stage.join(d, 1002)
            expect.truthy(stage.joined(d, 1002, 90), "taken over again")
            expect.equal(readBalance(d, 1002), 40, "a crash after the save applies nothing again")
        end)
    end)
end
