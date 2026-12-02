local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransferFormat = require("../../../bench/transfers/TransferFormat")
local findStored = require("../../../bench/transfers/findStored")
local pairKey = require("../../../bench/transfers/pairKey")
local pairNumber = require("../../../bench/transfers/pairNumber")
local readBalance = require("../../../bench/transfers/readBalance")
local runOnStage = require("../../../bench/transfers/runOnStage")
local startPair = require("../../../bench/transfers/startPair")

return function(spec: SpecTypes.Spec)
    spec.test("a transfer withdrawn before it left gives the debit back, and the pair goes on", function(expect)
        local world = runOnStage(31, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            startPair(stage, a, b)
            local gift = stage.gift(a, 1001, 1002, 30)
            assert(gift ~= nil, "no gift")
            expect.equal(readBalance(a, 1001), 70, "the debit is in memory")
            expect.equal(
                a.inbox.withdraw(1001, pairKey(stage.world, "player/u1001", "player/u1002", 1)),
                { ok = true, value = nil }
            )
            expect.equal(readBalance(a, 1001), 100, "given back in the same change")
            expect.equal(a.inbox.outgoing(1001), {})
            expect.equal(gift.status(), "failed")
            expect.equal(gift.result(), { ok = false, reason = "Withdrawn" })
            expect.equal(
                a.inbox.withdraw(1001, pairKey(stage.world, "player/u1001", "player/u1002", 1)),
                { ok = false, reason = "TooLate" },
                "a second withdrawal finds nothing"
            )
            local next = stage.gift(a, 1001, 1002, 20)
            assert(next ~= nil, "no second gift")
            stage.sleep(25)
            expect.equal(next.status(), "done", "the next entry of the pair goes over the gap")
            expect.equal(readBalance(b, 1002), 20)
            expect.equal(readBalance(a, 1001), 80)
            stage.sleep(11)
        end)
        local source, target = findStored(world, "player/u1001"), findStored(world, "player/u1002")
        assert(source ~= nil and target ~= nil, "no record")
        expect.equal(
            source.sent,
            { ["player/u1002"] = pairNumber(world, "player/u1001", 2) },
            "a sequence number never goes down"
        )
        expect.equal(source.outbox, {})
        expect.equal(target.applied, { ["player/u1001"] = pairNumber(world, "player/u1001", 2) })
    end)

    spec.test("once its delivery started, a transfer is never withdrawn and arrives once", function(expect)
        runOnStage(32, function(stage)
            local a, b = stage.node("A"), stage.node("B")
            startPair(stage, a, b)
            -- The deposit fails and is tried again: it may have landed, so it is on its way.
            local heal = stage.world.faults.add({
                kind = "error",
                op = "UpdateAsync",
                store = TransferFormat.PLAYER_STORE,
                key = "u1002",
            })
            local gift = stage.gift(a, 1001, 1002, 30)
            assert(gift ~= nil, "no gift")
            stage.sleep(3)
            expect.truthy(
                a.inbox.outgoing(1001)[pairKey(stage.world, "player/u1001", "player/u1002", 1)] ~= nil,
                "still in the outbox"
            )
            expect.equal(
                a.inbox.withdraw(1001, pairKey(stage.world, "player/u1001", "player/u1002", 1)),
                { ok = false, reason = "TooLate" }
            )
            expect.equal(readBalance(a, 1001), 70, "nothing given back")
            heal()
            stage.sleep(80)
            expect.equal(gift.status(), "done")
            expect.equal(readBalance(b, 1002), 30, "credited once")
        end)
    end)

    spec.test("a record this server does not hold withdraws nothing", function(expect)
        runOnStage(33, function(stage)
            local a = stage.node("A")
            startPair(stage, a, nil)
            expect.equal(a.inbox.withdraw(1002, "player/u1001#1"), { ok = false, reason = "NotLoaded" })
            expect.equal(a.inbox.withdraw(1001, "player/u1002#9"), { ok = false, reason = "TooLate" })
        end)
    end)
end
