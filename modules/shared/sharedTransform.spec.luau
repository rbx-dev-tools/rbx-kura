local SharedTypes = require("./SharedTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local estimateBytes = require("../../src/libraries/estimateBytes")
local inferValidator = require("../../src/core/slices/inferValidator")
local sharedTransform = require("./sharedTransform")

type Bank = { bank: number }

local DEFAULT: Bank = { bank = 0 }

local function rules(maxWriters: number?): SharedTypes.Rules
    local validate = inferValidator(DEFAULT)
    return {
        run = {
            add = function(data: unknown, amount: unknown): (unknown, unknown)
                local bank = data :: Bank
                bank.bank += amount :: number
                return bank, nil
            end,
            take = function(data: unknown, amount: unknown): (unknown, unknown)
                local bank = data :: Bank
                if bank.bank < (amount :: number) then
                    return nil, "Poor"
                end
                bank.bank -= amount :: number
                return bank, nil
            end,
            grow = function(_data: unknown, _args: unknown): (unknown, unknown)
                return { bank = 0, text = string.rep("x", 500) }, nil
            end,
            raise = function(_data: unknown, _args: unknown): (unknown, unknown)
                error("boom", 0)
            end,
            wrong = function(_data: unknown, _args: unknown): (unknown, unknown)
                return { bank = "many" }, nil
            end,
        },
        default = DEFAULT,
        validate = validate,
        maxBytes = 200,
        maxWriters = maxWriters or 10,
        measure = function(value: unknown): number
            return estimateBytes(value)
        end,
    }
end

local function sent(
    writer: string,
    seq: number,
    operation: string,
    args: unknown,
    retry: boolean?,
    seen: number?,
    ack: number?
): SharedTypes.Sent
    return {
        writer = writer,
        seq = seq,
        operation = operation,
        args = args,
        seen = seen or 0,
        retry = retry == true,
        ack = ack or 0,
    }
end

local function bankOf(stored: SharedTypes.Stored?): number?
    if stored == nil then
        return nil
    end
    local data = stored.data :: Bank
    return data.bank
end

return function(spec: SpecTypes.Spec)
    spec.test("a fresh key applies the operations of each writer in order", function(expect)
        local stored, answers = sharedTransform(nil, {
            sent("b", 2, "take", 5),
            sent("a", 1, "add", 10),
            sent("b", 1, "add", 3),
        }, rules())
        assert(stored ~= nil, "nothing written")
        -- Writers in name order: a then b; b in seq order: add 3, then take 5.
        expect.equal(bankOf(stored), 8)
        expect.equal(stored.version, 1)
        expect.equal(stored.writers.a, { seq = 1, at = 1, refused = {} })
        expect.equal(stored.writers.b, { seq = 2, at = 1, refused = {} })
        expect.equal(answers["b#2"], { kind = "applied" })
    end)

    spec.test("a replayed call writes nothing and answers from the log", function(expect)
        local first = { sent("a", 1, "add", 10), sent("a", 2, "take", 50) }
        local stored, answers = sharedTransform(nil, first, rules())
        assert(stored ~= nil, "nothing written")
        expect.equal(answers["a#2"], { kind = "refused", refusal = { reason = "Refused", detail = "Poor" } })
        local again, replayed = sharedTransform(stored, first, rules())
        expect.equal(again, nil, "the replay writes nothing")
        expect.equal(replayed["a#1"], { kind = "applied" })
        expect.equal(replayed["a#2"], { kind = "refused", refusal = { reason = "Refused", detail = "Poor" } })
    end)

    spec.test("a retry with new operations applies only the new ones, once", function(expect)
        local stored = sharedTransform(nil, { sent("a", 1, "add", 10), sent("a", 2, "take", 50) }, rules())
        local next, answers = sharedTransform(stored, {
            sent("a", 1, "add", 10, true),
            sent("a", 2, "take", 50, true),
            sent("a", 3, "add", 1),
        }, rules())
        assert(next ~= nil, "nothing written")
        expect.equal(bankOf(next), 11, "the 10 counted once")
        expect.equal(next.writers.a.seq, 3)
        expect.equal(next.writers.a.refused, { ["2"] = { reason = "Refused", detail = "Poor" } }, "kept for this call")
        expect.equal(answers["a#3"], { kind = "applied" })
    end)

    spec.test("a refusal stays in the log until its writer acknowledges it", function(expect)
        local stored = sharedTransform(nil, { sent("p", 1, "take", 50) }, rules())
        -- Answered in memory, then a second intent sent after a save that still held the first.
        stored = sharedTransform(stored, { sent("p", 2, "add", 1, false, 1, 0) }, rules())
        assert(stored ~= nil, "nothing written")
        expect.equal(stored.writers.p.refused, { ["1"] = { reason = "Refused", detail = "Poor" } })
        -- The next load of the record sends both again: the first is still refused.
        local _, answers =
            sharedTransform(stored, { sent("p", 1, "take", 50, true), sent("p", 2, "add", 1, true) }, rules())
        expect.equal(answers["p#1"], { kind = "refused", refusal = { reason = "Refused", detail = "Poor" } })
        expect.equal(answers["p#2"], { kind = "applied" })
        -- Once a saved snapshot holds both answers, the log forgets them.
        local after = sharedTransform(stored, { sent("p", 3, "add", 1, false, 2, 2) }, rules())
        assert(after ~= nil, "nothing written")
        expect.equal(after.writers.p.refused, {})
    end)

    spec.test("a refused operation leaves the value to the next one", function(expect)
        local stored, answers = sharedTransform(
            { shared = 1, version = 4, data = { bank = 3 }, writers = {}, floor = 0 },
            {
                sent("a", 1, "raise", nil),
                sent("a", 2, "grow", nil),
                sent("a", 3, "wrong", nil),
                sent("a", 4, "missing", nil),
                sent("a", 5, "add", 1),
            },
            rules()
        )
        assert(stored ~= nil, "nothing written")
        expect.equal(bankOf(stored), 4)
        expect.equal(stored.version, 5)
        local function reason(id: string): string?
            local answer = answers[id]
            return if answer.kind == "refused" then answer.refusal.reason else nil
        end
        expect.equal(reason("a#1"), "Raised")
        expect.equal(reason("a#2"), "TooLarge")
        expect.equal(reason("a#3"), "Invalid")
        expect.equal(reason("a#4"), "UnknownOperation")
    end)

    spec.test("the log is bounded and a retry past its bound is unknown, never applied twice", function(expect)
        local stored = sharedTransform(nil, { sent("a", 1, "add", 10) }, rules(2))
        stored = sharedTransform(stored, { sent("b", 1, "add", 1) }, rules(2))
        stored = sharedTransform(stored, { sent("c", 1, "add", 1) }, rules(2))
        assert(stored ~= nil, "nothing written")
        expect.equal(stored.writers.a, nil, "the oldest writer went")
        expect.equal(stored.floor, 1)
        local again, answers = sharedTransform(stored, { sent("a", 1, "add", 10, true, 0) }, rules(2))
        expect.equal(again, nil)
        expect.equal(answers["a#1"], { kind = "unknown", floor = 1 })
        local seenAfter = sharedTransform(stored, { sent("a", 2, "add", 5, true, 3) }, rules(2))
        expect.equal(bankOf(seenAfter), 17, "a retry made after the eviction cannot have landed before it")
        local fresh = sharedTransform(stored, { sent("a", 2, "add", 5, false, 0) }, rules(2))
        expect.equal(bankOf(fresh), 17, "a first send is applied")
    end)

    spec.test("an erased key and a key of another kind refuse everything", function(expect)
        local erased, answers = sharedTransform({ shared = 1, version = 2, writers = {}, floor = 0, erased = true }, {
            sent("a", 1, "add", 1),
        }, rules())
        expect.equal(erased, nil)
        expect.equal(answers["a#1"], { kind = "refused", refusal = { reason = "Erased", detail = nil } })
        local other, refused = sharedTransform({ meta = {}, data = {} }, { sent("a", 1, "add", 1) }, rules())
        expect.equal(other, nil)
        local answer = refused["a#1"]
        expect.equal(if answer.kind == "refused" then answer.refusal.reason else nil, "Corrupt")
    end)
end
