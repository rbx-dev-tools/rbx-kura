local PlayerDataTypes = require("../PlayerDataTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local attempt = require("./attempt")
local createPending = require("./createPending")
local refusedPending = require("./refusedPending")

return function(spec: SpecTypes.Spec)
    spec.test("a pending settles once and tells everybody who asked", function(expect)
        local raised: { string } = {}
        local control = createPending("a>b#1", function(message: string)
            table.insert(raised, message)
        end)
        local pending = control.pending
        expect.equal(pending.id, "a>b#1")
        expect.equal(pending.status(), "pending")
        expect.equal(pending.result(), nil)

        local heard: { PlayerDataTypes.Result<nil> } = {}
        pending.settled(function(result)
            table.insert(heard, result)
        end)
        local forget = pending.settled(function(result)
            table.insert(heard, result)
        end)
        forget()
        local awaited: PlayerDataTypes.Result<nil>? = nil
        local waiter = coroutine.create(function()
            awaited = pending.await()
        end)
        coroutine.resume(waiter)
        expect.equal(awaited, nil, "still waiting")

        control.settle("done", { ok = true, value = nil })
        control.settle("failed", { ok = false, reason = "Late" })
        expect.equal(pending.status(), "done")
        expect.equal(#heard, 1, "one listener was left")
        expect.truthy(heard[1].ok, "done")
        expect.truthy(awaited ~= nil, "the waiter was resumed")

        local after: PlayerDataTypes.Result<nil>? = nil
        pending.settled(function(result)
            after = result
        end)
        expect.truthy(after ~= nil, "a listener that comes late is called at once")
        expect.truthy(pending.await().ok, "await after the fact returns at once")
        expect.equal(#raised, 0)
    end)

    spec.test("a listener that throws does not stop the others", function(expect)
        local raised: { string } = {}
        local control = createPending("a>b#2", function(message: string)
            table.insert(raised, message)
        end)
        local called = false
        control.pending.settled(function()
            error("boom", 0)
        end)
        control.pending.settled(function()
            called = true
        end)
        control.settle("unresolved", { ok = false, reason = "SessionEnded" })
        expect.truthy(called, "the second listener")
        expect.equal(#raised, 1)
        expect.equal(string.find(raised[1], "boom\n", 1, true), 1, "the error, then its stack")
        expect.equal(control.pending.status(), "unresolved")
    end)

    spec.test("a refusal is a pending that failed from the start", function(expect)
        local pending = refusedPending("a>b", function() end, "Frozen", "why")
        expect.equal(pending.status(), "failed")
        expect.equal(pending.result(), { ok = false, reason = "Frozen", detail = "why" })
    end)

    spec.test("attempt gives the error text with the stack it was raised on, or nothing", function(expect)
        local function thrower()
            error("no", 0)
        end
        local problem = attempt(function()
            thrower()
        end) or ""
        expect.equal(string.find(problem, "no\n", 1, true), 1, "the text of the error comes first")
        expect.truthy(string.find(problem, "function thrower", 1, true), "the function that raised is in the stack")
        expect.equal(attempt(function() end), nil)
    end)
end
