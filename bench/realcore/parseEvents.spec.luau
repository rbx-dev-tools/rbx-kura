local SpecTypes = require("../spec/SpecTypes")
local parseEvents = require("./parseEvents")
local serde = require("@lune/serde")

local function decode(json: string): unknown
    return serde.decode("json", json)
end

local function line(role: string, n: number, at: number): string
    local event = {
        kind = "event",
        role = role,
        scenario = "handoff",
        name = "load",
        n = n,
        at = at,
        t = 1.5,
        fields = { ok = true },
    }
    return "REALCORE-RECORD " .. serde.encode("json", event)
end

return function(spec: SpecTypes.Spec)
    spec.test("events are read behind the prefix, wherever it is in the line, and chatter is ignored", function(expect)
        local events, unreadable = parseEvents({
            "a server said something",
            line("A", 1, 1000),
            "INFO " .. line("B", 1, 900),
        }, decode)
        expect.equal(unreadable, 0)
        expect.equal(#events, 2)
        expect.equal(events[1].role, "B", "in the order of the wall clocks")
        expect.equal(events[2].fields.ok, true)
    end)

    spec.test("an event printed and then returned counts once", function(expect)
        local events = parseEvents({ line("A", 1, 1000), line("A", 1, 1000) }, decode)
        expect.equal(#events, 1)
    end)

    spec.test("two events of one server at the same instant keep the order they were sent in", function(expect)
        local events = parseEvents({ line("A", 2, 1000), line("A", 1, 1000) }, decode)
        expect.equal(events[1].n, 1)
        expect.equal(events[2].n, 2)
    end)

    spec.test("a line with the prefix that is not an event is counted, not read", function(expect)
        local events, unreadable = parseEvents({
            "REALCORE-RECORD {not json",
            'REALCORE-RECORD {"kind":"event","role":"A"}',
            line("A", 1, 1000),
        }, decode)
        expect.equal(#events, 1)
        expect.equal(unreadable, 2)
    end)
end
