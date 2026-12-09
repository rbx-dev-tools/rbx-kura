local SpecTypes = require("../../bench/spec/SpecTypes")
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

-- The same future state as the zone stores it: no `by`, which is read back from the id.
local function stored(id: string): { [string]: unknown }
    local future = prepared(id)
    return {
        id = future.id,
        participants = future.participants,
        steps = future.steps,
        slices = future.slices,
        at = future.at,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a record that holds nothing of a transaction carries no zone", function(expect)
        expect.equal(mergeTransaction(nil, nil, 20), nil)
        expect.equal(mergeTransaction({}, { resolved = {} }, 20), nil)
        expect.equal(mergeTransaction("not a zone", 12, 20), nil)
    end)

    spec.test(
        "a prepare stores the future state beside the data, and storing it again changes nothing",
        function(expect)
            local asked = { resolved = {}, prepare = prepared("t1") }
            local zone = mergeTransaction(nil, asked, 20)
            expect.equal(zone, { pending = stored("t1"), resolved = {} })
            expect.equal(mergeTransaction(zone, asked, 20), zone, "the merge of its own result is that result")
        end
    )

    spec.test("a save that asks for nothing carries a stored transaction through untouched", function(expect)
        local key = { pending = stored("t1"), resolved = { t0 = 1 } }
        expect.equal(mergeTransaction(key, nil, 20), key)
        expect.equal(mergeTransaction(key, { resolved = {} }, 20), key, "memory is never the source")
    end)

    spec.test("one transaction at a time: a prepare is refused while another is pending", function(expect)
        local key = { pending = stored("t1"), resolved = {} }
        local zone = mergeTransaction(key, { prepare = prepared("t2") }, 20)
        expect.equal(zone, key)
    end)

    spec.test("a prepare is refused for a transaction the key already resolved", function(expect)
        for _, signed in { 1, -1 } do
            local key = { resolved = { t1 = signed } }
            local zone = mergeTransaction(key, { prepare = prepared("t1") }, 20)
            expect.equal(zone, { resolved = { t1 = signed } }, tostring(signed))
        end
    end)

    spec.test("a resolve removes the pending state and records the outcome, in one result", function(expect)
        local key = { pending = stored("t1"), resolved = {} }
        expect.equal(
            mergeTransaction(key, { resolve = { id = "t1", outcome = "applied" } }, 20),
            { resolved = { t1 = 1 } }
        )
        expect.equal(
            mergeTransaction(key, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { resolved = { t1 = -1 } },
            "an aborted outcome is stored as -n"
        )
    end)

    spec.test("a resolve records the outcome where the prepare never landed", function(expect)
        expect.equal(
            mergeTransaction(nil, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { resolved = { t1 = -1 } }
        )
    end)

    spec.test("an outcome in a key never changes, and resolving again changes nothing", function(expect)
        local key = { resolved = { t1 = -1 } }
        local again = mergeTransaction(key, { resolve = { id = "t1", outcome = "applied" } }, 20)
        expect.equal(again, key)
        local once = mergeTransaction({ pending = stored("t1") }, { resolve = { id = "t1", outcome = "applied" } }, 20)
        expect.equal(mergeTransaction(once, { resolve = { id = "t1", outcome = "applied" } }, 20), once)
    end)

    spec.test("a resolve leaves the pending state of another transaction alone", function(expect)
        local key = { pending = stored("t2"), resolved = {} }
        expect.equal(
            mergeTransaction(key, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { pending = stored("t2"), resolved = { t1 = -1 } }
        )
    end)

    spec.test("a resolve goes before a prepare asked in the same snapshot", function(expect)
        local asked = { resolve = { id = "t1", outcome = "aborted" }, prepare = prepared("t2") }
        expect.equal(mergeTransaction({ pending = stored("t1") }, asked, 20), { resolved = { t1 = -1 } })
    end)

    spec.test("only the most recent outcomes are kept, and the count never restarts", function(expect)
        local zone: unknown = nil
        for index = 1, 5 do
            zone = mergeTransaction(zone, { resolve = { id = `t{index}`, outcome = "applied" } }, 3)
        end
        expect.equal(zone, { resolved = { t3 = 3, t4 = 4, t5 = 5 } })
        expect.equal(readZone(zone).count, 5, "the count is the highest n kept")
        -- A stored count is not read: the next outcome follows the highest n kept.
        local odd = { resolved = { t9 = 9 }, count = 2 }
        expect.equal(
            mergeTransaction(odd, { resolve = { id = "t10", outcome = "aborted" } }, 3),
            { resolved = { t9 = 9, t10 = -10 } }
        )
        -- Kept at one, the outcome just recorded is the one kept, so the count goes on from it.
        local one: unknown = nil
        for index = 1, 3 do
            one = mergeTransaction(one, { resolve = { id = `t{index}`, outcome = "aborted" } }, 1)
        end
        expect.equal(one, { resolved = { t3 = -3 } })
    end)

    spec.test("what is not an outcome or not a future state is not read as one", function(expect)
        local key = {
            pending = { id = "t1", participants = "nobody" },
            resolved = {
                t0 = { outcome = "applied", n = 1 },
                t1 = 0,
                t2 = 1.5,
                t4 = "applied",
                [3] = 2,
            },
        }
        local empty = { resolved = key.resolved }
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
        local key = { pending = foreign, resolved = {} }
        expect.equal(mergeTransaction(key, nil, 20), { pending = foreign, resolved = {} })
        local prepare = { id = "t2", participants = {}, slices = {}, steps = {}, by = "job", at = 1 }
        expect.equal(
            mergeTransaction(key, { prepare = prepare }, 20),
            { pending = foreign, resolved = {} },
            "no other transaction takes its place"
        )
        expect.equal(
            mergeTransaction(key, { resolve = { id = "t1", outcome = "aborted" } }, 20),
            { pending = foreign, resolved = { t1 = -1 } },
            "a resolve of the id it seems to carry does not lift it"
        )
        local read = readZone(key)
        expect.equal(read.pending, nil)
        expect.equal(read.foreign, foreign)
        expect.equal(readZone({ resolved = {} }).foreign, nil)
    end)
end
