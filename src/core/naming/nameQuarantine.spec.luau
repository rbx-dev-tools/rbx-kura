-- Requirement I4, design 32.4: the quarantine copy of a record lives in the store `quarantine` of
-- the same game, environment and data version, under a key that names the record, one per record.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local nameQuarantine = require("./nameQuarantine")

return function(spec: SpecTypes.Spec)
    spec.test("each kind of record has a key of its own in one quarantine store", function(expect)
        local context: NamingTypes.Context = { game = "mygame", environment = "test", dataVersion = 3 }
        expect.equal(
            nameQuarantine(context, 1234567890, false),
            { store = "mygame.quarantine.test.v3", key = "u1234567890" }
        )
        expect.equal(
            nameQuarantine(context, "plot-17", false),
            { store = "mygame.quarantine.test.v3", key = "wplot-17" }
        )
        expect.equal(
            nameQuarantine(context, "slot/u1234567890.s2", false),
            { store = "mygame.quarantine.test.v3", key = "u1234567890.s2" }
        )
        expect.equal(
            nameQuarantine(context, "member/u1234567890.wplot-17", false),
            { store = "mygame.quarantine.test.v3", key = "u1234567890.wplot-17" }
        )
    end)

    spec.test("an isolated tester gets the copies of their override", function(expect)
        local context: NamingTypes.Context = {
            game = "mygame",
            environment = "staging",
            dataVersion = 3,
            testers = { [1234567890] = { tester = "fresh" } },
        }
        expect.equal(
            nameQuarantine(context, 1234567890, false),
            { store = "mygame.quarantine.staging.v3", key = "u1234567890.tfresh" }
        )
        expect.equal(
            nameQuarantine(context, "slot/u1234567890.s2", false),
            { store = "mygame.quarantine.staging.v3", key = "u1234567890.tfresh.s2" }
        )
    end)

    spec.test("an id that names no record raises, and Studio never names production", function(expect)
        local production: NamingTypes.Context = { game = "mygame", environment = "production", dataVersion = 1 }
        expect.equal(pcall(nameQuarantine, production, "a/b", false), false)
        expect.equal(pcall(nameQuarantine, production, 1234567890, true), false)
    end)
end
