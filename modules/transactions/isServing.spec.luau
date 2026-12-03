-- A session whose release is under way still holds its record, and is asked nothing: each place
-- that asks is called here with such a session.
local KuraTypes = require("../../src/KuraTypes")
local ModuleBenchTypes = require("../../bench/modules/ModuleBenchTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local commitRefusal = require("./commitRefusal")
local createPending = require("../../src/libraries/createPending")
local createTransactionBench = require("../../bench/modules/createTransactionBench")
local isServing = require("./isServing")
local prepareParticipant = require("./prepareParticipant")
local readZone = require("./readZone")
local resolveParticipant = require("./resolveParticipant")

local USER = 1234567890
local KEY = "u1234567890"

-- A bench whose record is being released: the write of the release failed, and waits to be sent
-- again.
local function releasing(): (ModuleBenchTypes.TransactionBench, KuraTypes.Session)
    local bench = createTransactionBench()
    local session = bench.load(USER)
    bench.host.apply(session, "Coins.earn", 50, nil, "game")
    bench.store.saveAsync(USER)
    bench.world.failNext("UpdateAsync", KEY, "before")
    bench.host.services.tasks.spawn(function()
        bench.store.releaseAsync(session)
    end)
    return bench, session
end

local function holdOn(
    member: TransactionTypes.Member,
    session: KuraTypes.Session,
    phase: TransactionTypes.Phase
): TransactionTypes.Hold
    local prepared: TransactionTypes.Prepared = {
        id = "t1",
        participants = { session.record },
        steps = { { operation = "Coins.spend", args = 5 } },
        slices = { "coins" },
        by = "a",
        at = 1,
    }
    return { member = member, name = session.record, session = session, prepared = prepared, phase = phase }
end

return function(spec: SpecTypes.Spec)
    spec.test("a session that is releasing holds its record and no longer serves it", function(expect)
        local bench, session = releasing()
        expect.equal(bench.host.isHeld(session), true)
        expect.equal(isServing(bench.state.host, session), false)
        bench.world.advance(5)
        expect.equal(bench.host.isHeld(session), false, "the release was sent again and landed")
        expect.equal(isServing(bench.state.host, session), false)
        expect.equal(isServing(bench.state.host, bench.load(USER)), true)
    end)

    spec.test("a releasing session is asked for no prepare and no resolve", function(expect)
        local bench, session = releasing()
        local hold = holdOn(bench.state.members[1], session, "reserved")
        local prepared: boolean? = nil
        bench.host.services.tasks.spawn(function()
            prepared = prepareParticipant(hold)
        end)
        expect.equal(prepared, false)
        expect.equal(hold.phase, "reserved", "no write was asked for")
        expect.equal(readZone(bench.host.zone(session, TransactionFormat.ZONE)).prepare, nil)

        hold.phase = "prepared"
        bench.host.services.tasks.spawn(function()
            resolveParticipant(hold, "aborted")
        end)
        expect.equal(hold.phase, "prepared")
        expect.equal(readZone(bench.host.zone(session, TransactionFormat.ZONE)).resolve, nil)
    end)

    spec.test("a releasing participant refuses the commit as a record that is gone", function(expect)
        local bench, session = releasing()
        local run: TransactionTypes.Run = {
            id = "t1",
            participants = { session.record },
            holds = { holdOn(bench.state.members[1], session, "prepared") },
            control = createPending("t1", bench.host.services.tasks.resume, bench.state.raise),
            reported = false,
            finished = false,
        }
        expect.equal(commitRefusal(bench.state, run, bench.host.services.clocks.clock()), "NotLoaded")
    end)
end
