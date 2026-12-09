-- Prepared means a saved write after which the key holds the pending state: each of the two
-- checks is called here without the other, on a host whose save answers what the spec says, and
-- so is what `askWrite` keeps of memory.
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local askWrite = require("./askWrite")
local createTransactionBench = require("../../bench/modules/createTransactionBench")
local prepareParticipant = require("./prepareParticipant")
local readZone = require("./readZone")

local ZONE = TransactionFormat.ZONE
local USER = 1234567890

local function future(id: string, record: string): TransactionTypes.Prepared
    return {
        id = id,
        participants = { record },
        steps = { { operation = "Coins.spend", args = 5 } },
        slices = { "coins" },
        -- Read back from the id, up to its last ".": none in these ids.
        by = "",
        at = 1,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a save that was not saved prepares nothing, whatever memory holds", function(expect)
        local answer: KuraTypes.SaveOutcome = "Unknown"
        local bench = createTransactionBench(function(host: KuraTypes.Host)
            host.saveAsync = function(_: KuraTypes.Session): KuraTypes.SaveOutcome
                return answer
            end
        end)
        local session = bench.load(USER)
        local prepared = future("t1", session.record)
        -- Memory already shows the pending state: only a saved write may be believed.
        bench.host.setZone(session, ZONE, { pending = prepared, resolved = {} })
        local hold: TransactionTypes.Hold = {
            member = bench.state.members[1],
            name = session.record,
            session = session,
            prepared = prepared,
            phase = "reserved",
        }
        expect.equal(prepareParticipant(hold), false, "its outcome is unknown")
        expect.equal(hold.phase, "prepared", "the prepare may have landed: it needs a resolve write")
        answer = "Failed"
        expect.equal(prepareParticipant(hold), false)
        answer = "Saved"
        expect.equal(prepareParticipant(hold), true)
    end)

    spec.test("a saved write that did not store the prepare prepares nothing", function(expect)
        local bench = createTransactionBench(function(host: KuraTypes.Host)
            host.saveAsync = function(_: KuraTypes.Session): KuraTypes.SaveOutcome
                return "Saved"
            end
        end)
        local session = bench.load(USER)
        local hold: TransactionTypes.Hold = {
            member = bench.state.members[1],
            name = session.record,
            session = session,
            prepared = future("t1", session.record),
            phase = "reserved",
        }
        -- The merge refused it: the key already holds an outcome for this transaction.
        expect.equal(prepareParticipant(hold), false, "the key holds no pending state")
        bench.host.setZone(session, ZONE, { pending = future("t2", session.record), resolved = {} })
        expect.equal(prepareParticipant(hold), false, "nor does the one of another transaction count")
    end)

    spec.test("an ask keeps what memory knows of the key and replaces the ask before it", function(expect)
        local bench = createTransactionBench()
        local session = bench.load(USER)
        local inKey = future("t1", session.record)
        bench.host.setZone(session, ZONE, { pending = inKey, resolved = { t0 = 3 } })
        askWrite(bench.state.host, session, future("t2", session.record), nil)
        askWrite(bench.state.host, session, future("t3", session.record), nil)
        local memory = readZone(bench.host.zone(session, ZONE))
        expect.equal(memory.pending, inKey)
        expect.equal(memory.resolved, { t0 = { outcome = "applied", n = 3 } })
        expect.equal(memory.count, 3, "the highest n kept")
        expect.equal(memory.prepare and memory.prepare.id, "t3", "the last ask is the one the next write carries")
        askWrite(bench.state.host, session, nil, { id = "t1", outcome = "aborted" })
        memory = readZone(bench.host.zone(session, ZONE))
        expect.equal(memory.prepare, nil)
        expect.equal(memory.resolve, { id = "t1", outcome = "aborted" })
        expect.equal(memory.pending, inKey, "the key still holds it until a write says otherwise")
    end)
end
