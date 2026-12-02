local SpecTypes = require("../../../bench/spec/SpecTypes")
local inFlight = require("./inFlight")

return function(spec: SpecTypes.Spec)
    spec.test("an entry of an outbox, an inbox or a parked zone is value on its way", function(expect)
        expect.equal(inFlight({}), false, "no zone")
        expect.equal(inFlight({ outbox = {}, inbox = {}, parked = {} }), false, "empty zones")
        expect.equal(inFlight({ outbox = { ["player/u2#5"] = { seq = 5 } } }), true)
        expect.equal(inFlight({ inbox = { ["player/u2#5"] = { seq = 5 } } }), true)
        expect.equal(inFlight({ parked = { ["player/u2#5"] = { seq = 5 } } }), true)
        expect.equal(inFlight({ inbox = "unreadable" }), true, "a zone this build cannot read")
        expect.equal(inFlight({ index = { slot = true } }), false, "a zone that carries no value")
    end)

    spec.test("a transactions zone is on its way only while a transaction is pending", function(expect)
        local resolved = { ["trade/1"] = { outcome = "applied", n = 1 } }
        expect.equal(inFlight({ tx = { resolved = resolved, count = 1 } }), false, "a player who traded once")
        expect.equal(inFlight({ tx = { pending = { id = "trade/2" }, resolved = resolved, count = 1 } }), true)
        expect.equal(inFlight({ tx = { resolved = {}, count = 0, later = true } }), true, "a field it does not know")
    end)
end
