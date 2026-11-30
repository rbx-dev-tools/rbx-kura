local SpecTypes = require("../../../bench/spec/SpecTypes")
local TransactionTypes = require("./TransactionTypes")
local mergeTransaction = require("./mergeTransaction")
local readZone = require("./readZone")

local function prepared(id: string): TransactionTypes.Prepared
    return {
        id = id,
        participants = { "player/u1001", "player/u1002" },
        steps = { { operation = "Bag.give", args = { id = "sword" } } },
        slices = { "bag" },
        by = "job",
        at = 1,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a record that holds nothing of a transaction carries no zone", function(expect)
        expect.equal(mergeTransaction(nil, nil, 20), nil)
        expect.equal(mergeTransaction({}, { resolved = {}, count = 0 }, 20), nil)
        expect.equal(mergeTransaction("not a zone", 12, 20), nil)
    end)

    spec.test(
        "a prepare stores the future state beside the data, and storing it again changes nothing",
        function(expect)
            local asked = { resolved = {}, count = 0, prepare = prepared("t1") }
            local zone = mergeTransaction(nil, asked, 20)
            expect.equal(zone, { pending = prepared("t1"), resolved = {}, count = 0 })
            expect.equal(mergeTransaction(zone, asked, 20), zone, "the merge of its own result is that result")
        end
    )

    spec.test("a save that asks for nothing carries a stored transaction through untouched", function(expect)
        local stored = { pending = prepared("t1"), resolved = { t0 = { outcome = "applied", n = 1 } }, count = 1 }
        expect.equal(mergeTransaction(stored, nil, 20), stored)
        expect.equal(mergeTransaction(stored, { resolved = {}, count = 0 }, 20), stored, "memory is never the source")
    end)

    spec.test("one transaction at a time: a prepare is refused while another is pending", function(expect)
        local stored = { pending = prepared("t1"), resolved = {}, count = 0 }
        local zone = mergeTransaction(stored, { prepare = prepared("t2") }, 20)
        expect.equal(zone, stored)
    end)

    spec.test("a prepare is refused for a transaction the key already resolved", function(expect)
        for _, outcome in { "applied", "aborted" } do
            local stored = { resolved = { t1 = { outcome = outcome, n = 1 } }, count = 1 }
            local zone = mergeTransaction(stored, { prepare = prepared("t1") }, 20)
            expect.equal(zone, { resolved = { t1 = { outcome = outcome, n = 1 } }, count = 1 }, outcome)
        end
    end)

    spec.test("a resolve removes the pending state and records the outcome, in one result", function(expect)
        local stored = { pending = prepared("t1"), resolved = {}, count = 0 }
        expect.equal(
            mergeTransaction(stored, { resolve = { id = "t1", outcome = "applied" } }, 20),
            { resolved = { t1 = { outcome = "applied", n = 1 } }, count = 1 }
        )
        expect.equal(
            mergeTransaction(stored, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 }
        )
    end)

    spec.test("a resolve records the outcome where the prepare never landed", function(expect)
        expect.equal(
            mergeTransaction(nil, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 }
        )
    end)

    spec.test("an outcome in a key never changes, and resolving again changes nothing", function(expect)
        local stored = { resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 }
        local again = mergeTransaction(stored, { resolve = { id = "t1", outcome = "applied" } }, 20)
        expect.equal(again, stored)
        local once = mergeTransaction(
            { pending = prepared("t1") },
            { resolve = { id = "t1", outcome = "applied" } },
            20
        )
        expect.equal(mergeTransaction(once, { resolve = { id = "t1", outcome = "applied" } }, 20), once)
    end)

    spec.test("a resolve leaves the pending state of another transaction alone", function(expect)
        local stored = { pending = prepared("t2"), resolved = {}, count = 0 }
        expect.equal(
            mergeTransaction(stored, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { pending = prepared("t2"), resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 }
        )
    end)

    spec.test("a resolve goes before a prepare asked in the same snapshot", function(expect)
        local asked = { resolve = { id = "t1", outcome = "aborted" }, prepare = prepared("t2") }
        expect.equal(
            mergeTransaction({ pending = prepared("t1") }, asked, 20),
            { resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 }
        )
    end)

    spec.test("only the most recent outcomes are kept, and the count never restarts", function(expect)
        local zone: unknown = nil
        for index = 1, 5 do
            zone = mergeTransaction(zone, { resolve = { id = `t{index}`, outcome = "applied" } }, 3)
        end
        expect.equal(zone, {
            resolved = {
                t3 = { outcome = "applied", n = 3 },
                t4 = { outcome = "applied", n = 4 },
                t5 = { outcome = "applied", n = 5 },
            },
            count = 5,
        })
        -- A stored count lower than an outcome it holds is not trusted.
        local odd = { resolved = { t9 = { outcome = "applied", n = 9 } }, count = 2 }
        expect.equal(
            mergeTransaction(odd, { resolve = { id = "t10", outcome = "aborted" } }, 3),
            { resolved = { t9 = { outcome = "applied", n = 9 }, t10 = { outcome = "aborted", n = 10 } }, count = 10 }
        )
    end)

    spec.test("what is not an outcome or not a future state is not read as one", function(expect)
        local stored = {
            pending = { id = "t1", participants = "nobody" },
            resolved = {
                t0 = { outcome = "maybe", n = 1 },
                t2 = { outcome = "applied" },
                [3] = { outcome = "applied", n = 2 },
            },
            count = "many",
        }
        local empty = { resolved = stored.resolved, count = stored.count }
        expect.equal(mergeTransaction(empty, { resolve = { id = "t5", outcome = "later" } }, 20), nil)
        expect.equal(
            mergeTransaction(
                empty,
                { prepare = { id = "t1", participants = {}, slices = {}, steps = { { args = 1 } } } },
                20
            ),
            nil,
            "a step with no operation"
        )
    end)

    spec.test("a pending state that cannot be read is carried through every write untouched", function(expect)
        local foreign = { id = "t1", participants = "nobody", shape = { 2 } }
        local stored = { pending = foreign, resolved = {}, count = 0 }
        expect.equal(mergeTransaction(stored, nil, 20), { pending = foreign, resolved = {}, count = 0 })
        local prepare = { id = "t2", participants = {}, slices = {}, steps = {}, by = "job", at = 1 }
        expect.equal(
            mergeTransaction(stored, { prepare = prepare }, 20),
            { pending = foreign, resolved = {}, count = 0 },
            "no other transaction takes its place"
        )
        expect.equal(
            mergeTransaction(stored, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { pending = foreign, resolved = { t1 = { outcome = "aborted", n = 1 } }, count = 1 },
            "a resolve of the id it seems to carry does not lift it"
        )
        local read = readZone(stored)
        expect.equal(read.pending, nil)
        expect.equal(read.foreign, foreign)
        expect.equal(readZone({ resolved = {}, count = 0 }).foreign, nil)
    end)
end
