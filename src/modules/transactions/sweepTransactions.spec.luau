local SpecTypes = require("../../../bench/spec/SpecTypes")
local TradeFormat = require("../../../bench/transactions/TradeFormat")
local TransactionTypes = require("./TransactionTypes")
local TransferFormat = require("../../../bench/transfers/TransferFormat")
local atWrite = require("../../../bench/transactions/atWrite")
local decision = require("../../../bench/transactions/storedDecision")
local holds = require("../../../bench/transactions/heldItem")
local readRecord = require("../../core/record/readRecord")
local runOnTradeStage = require("../../../bench/transactions/runOnTradeStage")
local start = require("../../../bench/transactions/startPair")
local stored = require("../../../bench/transactions/storedPlayer")

local PLAYERS, DECISIONS = TransferFormat.PLAYER_STORE, TradeFormat.DECISION_STORE
local SELLER, BUYER = 1001, 1002

return function(spec: SpecTypes.Spec)
    spec.test(
        "the sweep resolves the records of a dead coordinator through short sessions and removes the key",
        function(expect)
            local item, id = "", ""
            local world = runOnTradeStage(12, function(stage)
                local a, s = stage.node("A"), stage.node("S")
                item = start(stage, a)
                atWrite(stage, "A", DECISIONS, 1, function()
                    a.server.crash()
                end)
                local trade = stage.trade(a, SELLER, BUYER, item, 30)
                assert(trade ~= nil, "no trade")
                id = trade.pending.id
                stage.sleep(2)
                local report: TransactionTypes.SweepReport? = nil
                s.server.spawn(function()
                    report = s.sweep({ id, "never-written" })
                end)
                stage.sleep(200)
                expect.equal(report, { removed = { id }, left = {}, absent = { "never-written" } })
            end)
            local sellerCoins, sellerHas, sellerZone = stored(world, SELLER, item)
            local buyerCoins, buyerHas, buyerZone = stored(world, BUYER, item)
            expect.equal({ sellerCoins, buyerCoins }, { 30, 70 })
            expect.equal({ sellerHas, buyerHas }, { false, true })
            expect.equal({ sellerZone.pending, buyerZone.pending }, {})
            expect.equal(world.backend.keys(DECISIONS), {})
            for _, userId in { SELLER, BUYER } do
                local record = readRecord((world.backend.read(PLAYERS, `u{userId}`)))
                assert(record ~= nil, "no record")
                expect.equal(record.meta.owner.sessionId, nil, "released by the sweep")
            end
        end
    )

    spec.test("the sweep leaves a record a live server holds, and the key with it", function(expect)
        runOnTradeStage(13, function(stage)
            local a, s = stage.node("A"), stage.node("S")
            local item = start(stage, a)
            -- The removal of the key fails: the coordinator leaves it to the sweep.
            stage.world.faults.add({ kind = "error", op = "RemoveAsync", server = "A", store = DECISIONS })
            local trade = stage.trade(a, SELLER, BUYER, item, 30)
            assert(trade ~= nil, "no trade")
            stage.sleep(12)
            expect.equal(trade.pending.status(), "done")
            expect.truthy(decision(stage.world, trade.pending.id), "the key is left")
            local report: TransactionTypes.SweepReport? = nil
            s.server.spawn(function()
                report = s.sweep({ trade.pending.id })
            end)
            stage.sleep(200)
            expect.equal(report, { removed = {}, left = { trade.pending.id }, absent = {} })
            expect.equal(holds(a, BUYER, item), true, "the live sessions were not touched")
            expect.equal(a.base.core.canMoveValue(BUYER), true)
        end)
    end)
end
