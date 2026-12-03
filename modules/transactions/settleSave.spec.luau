-- What a saved write tells the module about its record, called here with a hold, a zone seen and
-- a snapshot the spec made.
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local createTransactionBench = require("../../bench/modules/createTransactionBench")
local readZone = require("./readZone")
local settleSave = require("./settleSave")

local ZONE = TransactionFormat.ZONE
local USER = 1234567890

local function prepared(record: string): TransactionTypes.Prepared
    return {
        id = "t1",
        participants = { record },
        steps = { { operation = "Coins.spend", args = 5 } },
        slices = { "coins" },
        by = "b",
        at = 1,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a save that answered without writing proves nothing its snapshot asked for", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local future = prepared(session.record)
        local hold: TransactionTypes.Hold = {
            member = bench.state.members[1],
            name = session.record,
            session = session,
            prepared = future,
            phase = "asked",
            decision = "aborted",
        }
        bench.state.holds[session.sessionId] = hold
        local asked = { resolved = {}, count = 0, resolve = { id = "t1", outcome = "aborted" } }
        bench.host.setZone(session, ZONE, asked)
        local inKey = { pending = future, resolved = {}, count = 0 }
        local function save(written: boolean): KuraTypes.SaveContext
            return { session = session, revision = 7, releases = false, memory = { [ZONE] = asked }, written = written }
        end

        -- The key already held a release of this session, or this revision: nothing was merged.
        settleSave(bench.state, bench.state.members[1], session, "Saved", { [ZONE] = inKey }, save(false))
        expect.equal(hold.found, nil, "the outcome it asked for is in no key")
        expect.equal(hold.phase, "asked")
        expect.equal(bench.state.holds[session.sessionId], hold, "the slices stay reserved")
        local memory = readZone(bench.host.zone(session, ZONE))
        expect.equal(memory.pending, future, "memory follows the key, which still holds the future state")
        expect.equal(memory.resolve, { id = "t1", outcome = "aborted" }, "and the ask stays for the next write")

        -- The same answer from a call that wrote: the snapshot was merged into what it saw.
        settleSave(bench.state, bench.state.members[1], session, "Saved", { [ZONE] = inKey }, save(true))
        expect.equal(hold.found, "aborted")
        expect.equal(hold.phase, "resolved")
        expect.equal(bench.state.holds[session.sessionId], nil)
        expect.equal(readZone(bench.host.zone(session, ZONE)).resolve, nil)
    end)

    spec.test("an ask the key now carries the effect of is dropped from memory", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local future = prepared(session.record)
        local asked = { resolved = {}, count = 0, prepare = future }
        bench.host.setZone(session, ZONE, asked)
        local save: KuraTypes.SaveContext =
            { session = session, revision = 7, releases = false, memory = { [ZONE] = asked }, written = true }
        settleSave(bench.state, bench.state.members[1], session, "Saved", {}, save)
        local memory = readZone(bench.host.zone(session, ZONE))
        expect.equal(memory.pending, future, "the key holds the future state")
        expect.equal(memory.prepare, nil, "so the next write is not asked to store it again")
    end)

    spec.test("an outcome the key already holds is believed, written or not", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local hold: TransactionTypes.Hold = {
            member = bench.state.members[1],
            name = session.record,
            session = session,
            prepared = prepared(session.record),
            phase = "prepared",
        }
        bench.state.holds[session.sessionId] = hold
        local inKey = { resolved = { t1 = { outcome = "applied", n = 1 } }, count = 1 }
        local save: KuraTypes.SaveContext =
            { session = session, revision = 7, releases = false, memory = {}, written = false }
        settleSave(bench.state, bench.state.members[1], session, "Saved", { [ZONE] = inKey }, save)
        expect.equal(hold.found, "applied")
        expect.equal(bench.state.holds[session.sessionId], nil)
        expect.equal(#bench.world.failures, 0)
    end)

    spec.test("steps applied under an outcome the key holds as aborted are reported", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local hold: TransactionTypes.Hold = {
            member = bench.state.members[1],
            name = session.record,
            session = session,
            prepared = prepared(session.record),
            phase = "asked",
            decision = "committed",
        }
        bench.state.holds[session.sessionId] = hold
        local inKey = { resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 }
        local save: KuraTypes.SaveContext =
            { session = session, revision = 7, releases = false, memory = {}, written = true }
        settleSave(bench.state, bench.state.members[1], session, "Failed", { [ZONE] = inKey }, save)
        expect.equal(hold.found, nil, "a save that was not saved says nothing")
        settleSave(bench.state, bench.state.members[1], session, "Saved", { [ZONE] = inKey }, save)
        expect.equal(hold.found, "aborted", "the key is still what is reported")
        expect.equal(bench.world.counts["transactions.conflict"], 1)
        expect.equal(
            bench.world.failures,
            { `transactions: {session.record} applied t1, which its key holds as aborted` }
        )
    end)
end
