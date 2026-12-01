-- The signal of the library (review of the owner's helpers, items 6): every listener in order, a
-- listener disconnected during a fire is not called by it, `once` fires one time, an error raised
-- after a listener yielded still reaches `raise`, and with `yielded` a listener that yields is
-- reported and stopped (A12).
local LibraryTypes = require("./LibraryTypes")
local SpecTypes = require("../../bench/spec/SpecTypes")
local createSignal = require("./createSignal")

-- What a signal reports through `raise` in a test that expects nothing reported.
local function fail(message: string): ()
    error(message, 0)
end

-- Instantiated through typed variables: one solver does not infer what a signal carries.
type Raise = (message: string) -> ()
local createTextSignal: (raise: Raise, yielded: Raise?) -> LibraryTypes.Signal<string> = createSignal
local createEmptySignal: (raise: Raise, yielded: Raise?) -> LibraryTypes.Signal<> = createSignal

return function(spec: SpecTypes.Spec)
    spec.test("listeners run in the order they connected, and a cleanup disconnects", function(expect)
        local heard: { string } = {}
        local signal = createTextSignal(fail, nil)
        signal.connect(function(value: string)
            table.insert(heard, `a {value}`)
        end)
        local stop = signal.connect(function(value: string)
            table.insert(heard, `b {value}`)
        end)
        signal.fire("1")
        stop()
        signal.fire("2")
        expect.equal(heard, { "a 1", "b 1", "a 2" })
    end)

    spec.test("a listener disconnected by another during a fire is not called by it", function(expect)
        local heard: { string } = {}
        local signal = createEmptySignal(fail, nil)
        local stopSecond: () -> () = function() end
        signal.connect(function()
            table.insert(heard, "first")
            stopSecond()
        end)
        stopSecond = signal.connect(function()
            table.insert(heard, "second")
        end)
        signal.fire()
        expect.equal(heard, { "first" })
    end)

    spec.test("once fires one time, and its cleanup before the fire stops it", function(expect)
        local heard = 0
        local signal = createEmptySignal(fail, nil)
        signal.once(function()
            heard += 1
        end)
        local cancelled = signal.once(function()
            heard += 100
        end)
        cancelled()
        signal.fire()
        signal.fire()
        expect.equal(heard, 1)
    end)

    spec.test("an error raised after a listener yielded and was resumed reaches raise", function(expect)
        local raised: { string } = {}
        local signal = createEmptySignal(function(message: string)
            table.insert(raised, message)
        end, nil)
        local parked: thread? = nil
        local finished = false
        signal.connect(function()
            parked = coroutine.running()
            coroutine.yield()
            error("broken after the wait", 0)
        end)
        signal.connect(function()
            finished = true
        end)
        signal.fire()
        expect.truthy(finished, "the yield stopped no other listener")
        expect.equal(#raised, 0)
        local thread = parked
        if thread ~= nil then
            coroutine.resume(thread)
        end
        expect.equal(#raised, 1)
        expect.truthy(string.find(raised[1], "broken after the wait", 1, true) ~= nil, raised[1])
    end)

    spec.test("with yielded, a listener that yields is reported, stopped, and the others run", function(expect)
        local raised: { string } = {}
        local yielded: { string } = {}
        local signal = createEmptySignal(function(message: string)
            table.insert(raised, message)
        end, function(message: string)
            table.insert(yielded, message)
        end)
        local parked: thread? = nil
        local resumed = false
        signal.connect(function()
            parked = coroutine.running()
            coroutine.yield()
            resumed = true
        end)
        signal.connect(function()
            error("broken", 0)
        end)
        signal.fire()
        expect.equal(#yielded, 1)
        expect.truthy(string.find(yielded[1], "a listener yielded", 1, true) ~= nil, yielded[1])
        expect.equal(#raised, 1)
        expect.truthy(string.find(raised[1], "a listener raised", 1, true) ~= nil, raised[1])
        local thread = parked
        if thread ~= nil then
            expect.equal(coroutine.status(thread), "dead", "closed")
            coroutine.resume(thread)
        end
        expect.equal(resumed, false, "the rest of it never runs")
    end)
end
