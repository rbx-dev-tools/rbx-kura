local SpecTypes = require("../../bench/spec/SpecTypes")
local acknowledgeTransform = require("./acknowledgeTransform")
local decideTransform = require("./decideTransform")
local readDecision = require("./readDecision")

local PARTICIPANTS = { "player/u1001", "player/u1002" }

return function(spec: SpecTypes.Spec)
    spec.test("an absent key takes the decision asked for", function(expect)
        local value, state = decideTransform(nil, "committed", PARTICIPANTS, "job", 7)
        expect.equal(state, "committed")
        expect.equal(value, { state = "committed", participants = PARTICIPANTS, acknowledged = {}, by = "job", at = 7 })
        local _, aborted = decideTransform(nil, "aborted", PARTICIPANTS, "job", 7)
        expect.equal(aborted, "aborted")
    end)

    spec.test("a key that holds a decision keeps it, whoever asks and whatever they ask", function(expect)
        local first = decideTransform(nil, "aborted", PARTICIPANTS, "lifter", 7)
        local value, state = decideTransform(first, "committed", PARTICIPANTS, "coordinator", 9)
        expect.equal(state, "aborted", "the first decision wins")
        expect.equal(value, first, "written again as it is")
        local committed = decideTransform(nil, "committed", PARTICIPANTS, "coordinator", 7)
        local _, kept = decideTransform(committed, "aborted", PARTICIPANTS, "lifter", 9)
        expect.equal(kept, "committed")
    end)

    spec.test("the acknowledgements a key holds survive a decision asked again", function(expect)
        local decided = decideTransform(nil, "committed", PARTICIPANTS, "job", 7)
        local acknowledged = acknowledgeTransform(decided, { "player/u1001" })
        local value = decideTransform(acknowledged, "aborted", PARTICIPANTS, "other", 9)
        assert(value ~= nil, "no value")
        expect.equal(value.acknowledged, { ["player/u1001"] = true })
    end)

    spec.test("a value this build cannot read is never written over", function(expect)
        -- A later format of the decision, a bare string as DataForge stores it, a game's own store
        -- that holds something else.
        local odd: { unknown } = {
            12,
            "committed",
            { state = "maybe", participants = {} },
            { state = "committed" },
            { state = "committed", participants = { 1 } },
        }
        for _, stored in odd do
            local value, state = decideTransform(stored, "aborted", PARTICIPANTS, "job", 7)
            expect.equal(value, nil, "nothing is written")
            expect.equal(state, "unreadable")
        end
        expect.equal(readDecision({ state = "aborted", participants = { 1 } }), nil)
    end)

    spec.test("a decision of other participants is never adopted nor written over", function(expect)
        local theirs = decideTransform(nil, "committed", { "player/u1001", "player/u1003" }, "job", 7)
        local value, state = decideTransform(theirs, "aborted", PARTICIPANTS, "lifter", 9)
        expect.equal(value, nil, "nothing is written")
        expect.equal(state, "mismatched")
        local more = decideTransform(nil, "aborted", { "player/u1001", "player/u1002", "player/u1003" }, "job", 7)
        local _, over = decideTransform(more, "committed", PARTICIPANTS, "job", 9)
        expect.equal(over, "mismatched")
        local fewer = decideTransform(nil, "aborted", { "player/u1001" }, "job", 7)
        local _, under = decideTransform(fewer, "committed", PARTICIPANTS, "job", 9)
        expect.equal(under, "mismatched")
        -- The same participants in another order are the same transaction.
        local reversed = decideTransform(nil, "aborted", { "player/u1002", "player/u1001" }, "job", 7)
        local _, kept = decideTransform(reversed, "committed", PARTICIPANTS, "job", 9)
        expect.equal(kept, "aborted")
    end)

    spec.test("an acknowledgement is complete only when every participant is in it", function(expect)
        local decided = decideTransform(nil, "committed", PARTICIPANTS, "job", 7)
        local one, complete = acknowledgeTransform(decided, { "player/u1001" })
        expect.equal(complete, false, "one of two")
        assert(one ~= nil, "no value")
        expect.equal(one.acknowledged, { ["player/u1001"] = true })
        local same, still = acknowledgeTransform(one, { "player/u1001" })
        expect.equal(still, false, "the same one again")
        local both, done = acknowledgeTransform(same, { "player/u1002" })
        expect.equal(done, true)
        assert(both ~= nil, "no value")
        expect.equal(both.acknowledged, { ["player/u1001"] = true, ["player/u1002"] = true })
        expect.equal(both.state, "committed", "the decision itself is untouched")
    end)

    spec.test("a record that is no participant acknowledges nothing", function(expect)
        local decided = decideTransform(nil, "aborted", PARTICIPANTS, "job", 7)
        local value, complete = acknowledgeTransform(decided, { "player/u1003" })
        assert(value ~= nil, "no value")
        expect.equal(value.acknowledged, {})
        expect.equal(complete, false)
        local _, nothing = acknowledgeTransform(decided, {})
        expect.equal(nothing, false)
    end)

    spec.test("there is nothing to acknowledge in an absent key: nothing is written", function(expect)
        local value, complete = acknowledgeTransform(nil, PARTICIPANTS)
        expect.equal(value, nil)
        expect.equal(complete, false)
    end)

    spec.test("a stored decision is read with what it holds, and marks that are not true are dropped", function(expect)
        local stored = {
            state = "aborted",
            participants = PARTICIPANTS,
            acknowledged = { ["player/u1001"] = true, ["player/u1002"] = "yes", [3] = true },
        }
        expect.equal(readDecision(stored), {
            state = "aborted",
            participants = PARTICIPANTS,
            acknowledged = { ["player/u1001"] = true },
            by = "",
            at = 0,
        })
    end)
end
