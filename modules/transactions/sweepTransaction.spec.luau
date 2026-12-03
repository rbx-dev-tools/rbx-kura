-- The sweep of one decision key, on ports the spec makes: what it acknowledges depends only on
-- what the session it was given shows, never on the fact that a load returned.
local KuraTypes = require("../../src/KuraTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local TransactionTypes = require("./TransactionTypes")
local readDecision = require("./readDecision")
local sweepTransaction = require("./sweepTransaction")

local A, B = "player/u1001", "player/u1002"

type Bench = {
    ports: TransactionTypes.SweepPorts,
    keys: { [string]: unknown },
    -- What `open` answers for a record: a zone, or the reason no session is given.
    zones: { [string]: unknown },
    refused: { [string]: string },
    closed: { string },
    unreachable: { read: boolean, update: boolean, remove: boolean },
}

local function pending(id: string): unknown
    return { id = id, participants = { A, B }, steps = {}, slices = { "coins" }, by = "job", at = 1 }
end

local function createBench(): Bench
    local keys: { [string]: unknown } = {
        t1 = { state = "committed", participants = { A, B }, acknowledged = {}, by = "job", at = 1 },
    }
    local zones: { [string]: unknown } = {}
    local refused: { [string]: string } = {}
    local closed: { string } = {}
    local unreachable = { read = false, update = false, remove = false }
    local ports: TransactionTypes.SweepPorts = {
        decisions = {
            update = function(id: string, transform: (stored: unknown) -> unknown)
                assert(not unreachable.update, "unreachable")
                local value = transform(keys[id])
                if value ~= nil then
                    keys[id] = value
                end
            end,
            remove = function(id: string)
                assert(not unreachable.remove, "unreachable")
                keys[id] = nil
            end,
            read = function(id: string): unknown
                assert(not unreachable.read, "unreachable")
                return keys[id]
            end,
        },
        open = function(record: string): (KuraTypes.Session?, string?)
            if refused[record] ~= nil then
                return nil, refused[record]
            end
            return { id = record, sessionId = "sweep#" .. record, record = record }, nil
        end,
        close = function(session: KuraTypes.Session)
            table.insert(closed, session.record)
        end,
        zone = function(session: KuraTypes.Session, _: string): unknown
            return zones[session.record]
        end,
        wait = function(seconds: number): number
            return seconds
        end,
    }
    return { ports = ports, keys = keys, zones = zones, refused = refused, closed = closed, unreachable = unreachable }
end

local function acknowledged(bench: Bench): { [string]: boolean }?
    local decision = readDecision(bench.keys.t1)
    return if decision ~= nil then decision.acknowledged else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("a session that still holds the pending state is not acknowledged", function(expect)
        local bench = createBench()
        bench.zones[A] = { pending = pending("t1"), resolved = {}, count = 0 }
        expect.equal(sweepTransaction(bench.ports, "t1"), "left")
        expect.equal(acknowledged(bench), { [B] = true }, "the load of A returned and proved nothing")
        expect.equal(bench.closed, { A, B }, "every session opened is closed")

        -- A pending state nobody here can read may be this transaction: not acknowledged either.
        bench.zones[A] = { pending = { later = true }, resolved = {}, count = 0 }
        expect.equal(sweepTransaction(bench.ports, "t1"), "left")
        expect.equal(acknowledged(bench), { [B] = true })

        -- The pending state of another transaction says this one is resolved there.
        bench.zones[A] = { pending = pending("t2"), resolved = {}, count = 0 }
        expect.equal(sweepTransaction(bench.ports, "t1"), "removed")
        expect.equal(bench.keys.t1, nil)
        expect.equal(bench.closed, { A, B, A, A }, "a record already acknowledged is not opened again")
    end)

    spec.test("an erased record is acknowledged, one that cannot be taken is left", function(expect)
        local bench = createBench()
        bench.refused[A], bench.refused[B] = "Erased", "Held"
        expect.equal(sweepTransaction(bench.ports, "t1"), "left")
        expect.equal(acknowledged(bench), { [A] = true })
        expect.equal(bench.closed, {})
        bench.refused[B] = nil
        expect.equal(sweepTransaction(bench.ports, "t1"), "removed")
    end)

    spec.test("a key that is absent, or a store that cannot be reached, is said so", function(expect)
        local bench = createBench()
        expect.equal(sweepTransaction(bench.ports, "t0"), "absent")
        bench.unreachable.read = true
        expect.equal(sweepTransaction(bench.ports, "t1"), "left")
        bench.unreachable.read, bench.unreachable.update = false, true
        expect.equal(sweepTransaction(bench.ports, "t1"), "left")
        expect.equal(acknowledged(bench), {})
        bench.unreachable.update, bench.unreachable.remove = false, true
        expect.equal(sweepTransaction(bench.ports, "t1"), "left", "acknowledged, and still there")
        expect.equal(acknowledged(bench), { [A] = true, [B] = true })
        bench.unreachable.remove = false
        expect.equal(sweepTransaction(bench.ports, "t1"), "removed")
        expect.equal(sweepTransaction(bench.ports, "t1"), "absent")
    end)

    spec.test("a call that raised is tried again: one that landed and answered an error leaves no key", function(expect)
        local bench = createBench()
        local update, remove = bench.ports.decisions.update, bench.ports.decisions.remove
        local failures = { update = 1, remove = 1 }
        local waits: { number } = {}
        bench.ports.decisions.update = function(id: string, transform: (stored: unknown) -> unknown)
            update(id, transform)
            if failures.update > 0 then
                failures.update -= 1
                error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
            end
        end
        bench.ports.decisions.remove = function(id: string)
            if failures.remove > 0 then
                failures.remove -= 1
                error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)", 0)
            end
            remove(id)
        end
        bench.ports.wait = function(seconds: number): number
            table.insert(waits, seconds)
            return seconds
        end
        expect.equal(
            sweepTransaction(bench.ports, "t1"),
            "removed",
            "the acknowledgement and the removal are tried again"
        )
        expect.equal(bench.keys.t1, nil)
        expect.equal(#waits, 2, "one wait before each second try")
    end)
end
