-- Requirement N7: every subject goes to an id and back, through `idOf` and `subjectOf`, and to a
-- store and a key and back, through `nameRecord` and `parseName`; a slot and a member record live
-- in the player's own store, whose name ends with the user id, under every context.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local idOf = require("./idOf")
local locateRecord = require("./locateRecord")
local nameRecord = require("./nameRecord")
local parseName = require("./parseName")
local recordName = require("./recordName")
local subjectOf = require("./subjectOf")

local PLAYER = 1234567890

type Case = { subject: NamingTypes.Subject, id: number | string, store: string, key: string }

local CONTEXT: NamingTypes.Context = { game = "mygame", environment = "test", dataVersion = 2 }

local CASES: { Case } = {
    {
        subject = { kind = "player", userId = PLAYER },
        id = PLAYER,
        store = "mygame.player.test.v2",
        key = "u1234567890",
    },
    { subject = { kind = "world", id = "plot-17" }, id = "plot-17", store = "mygame.world.test.v2", key = "wplot-17" },
    {
        subject = { kind = "slot", userId = PLAYER, slot = "creative" },
        id = "slot/u1234567890.screative",
        store = "mygame.own.test.v2.u1234567890",
        key = "screative",
    },
    {
        subject = { kind = "member", userId = PLAYER, world = "plot-17" },
        id = "member/u1234567890.wplot-17",
        store = "mygame.own.test.v2.u1234567890",
        key = "wplot-17",
    },
}

return function(spec: SpecTypes.Spec)
    spec.test("every subject goes to its id, its name and back", function(expect)
        for _, case in CASES do
            expect.equal(idOf(case.subject), case.id, case.key)
            expect.equal(subjectOf(case.id), case.subject, case.key)
            local name = nameRecord(CONTEXT, case.id, false)
            expect.equal(name, { store = case.store, key = case.key })
            local context, _, subject = parseName(name)
            expect.equal(context, CONTEXT, case.store)
            expect.equal(subject, case.subject, case.store)
            expect.equal(locateRecord(CONTEXT, recordName(CONTEXT, case.id, false), false), name, case.key)
        end
    end)

    spec.test("the user id closes the store name, after the place, the run and the tester", function(expect)
        local context: NamingTypes.Context = {
            game = "mg",
            environment = "staging",
            dataVersion = 3,
            place = 12,
            testRun = "run1",
            testers = { [PLAYER] = { tester = "fresh" } },
        }
        local id = idOf({ kind = "slot", userId = PLAYER, slot = "1" })
        local name = nameRecord(context, id, false)
        expect.equal(name, { store = "mg.own.staging.v3.p12.rrun1.tfresh.u1234567890", key = "s1" })
        local parsed, kind, subject = parseName(name)
        expect.equal(kind, "own")
        expect.equal(subject, { kind = "slot", userId = PLAYER, slot = "1" })
        expect.truthy(
            parsed ~= nil and parsed.tester == "fresh" and parsed.testRun == "run1",
            "tester and run read back"
        )
        -- Another player is not isolated: no tester in their store.
        local other = nameRecord(context, idOf({ kind = "member", userId = 1234567892, world = "w1" }), false)
        expect.equal(other.store, "mg.own.staging.v3.p12.rrun1.u1234567892")
        expect.equal(locateRecord(context, "slot/u1234567890.s1", false), name)
    end)

    spec.test("a Studio test player has its own store in the studio environment only", function(expect)
        local studio: NamingTypes.Context = { game = "mygame", environment = "studio", dataVersion = 1 }
        local id = idOf({ kind = "slot", userId = -1, slot = "1" })
        expect.equal(id, "slot/u-1.s1")
        expect.equal(nameRecord(studio, id, true), { store = "mygame.own.studio.v1.u-1", key = "s1" })
        expect.fails(function()
            nameRecord(CONTEXT, id, false)
        end, "a negative user id outside Studio")
        expect.equal(locateRecord(CONTEXT, "slot/u-1.s1", false), nil)
    end)

    spec.test("an id that names nothing is refused both ways", function(expect)
        for _, id in { "slot/u1.wplot", "member/u1.s1", "slot/u01.s1", "slot/u1.s", "slot/1.s1", "guild/u1.s1", "a.b" } do
            expect.equal(subjectOf(id), nil, id)
            expect.equal(locateRecord(CONTEXT, id, false), nil, id)
        end
        expect.equal(subjectOf(1.5), nil)
        expect.fails(function()
            idOf({ kind = "slot", userId = PLAYER, slot = "a.b" })
        end, "a separator in a slot")
        expect.fails(function()
            nameRecord(CONTEXT, "slot/u1.wplot", false)
        end, "a slot id with a world key")
        -- A key of the own store that names neither a slot nor a world, and a store with no user.
        expect.equal((parseName({ store = "mygame.own.test.v2.u1234567890", key = "x1" })), nil)
        expect.equal((parseName({ store = "mygame.own.test.v2", key = "s1" })), nil)
        expect.equal((parseName({ store = "mygame.player.test.v2.u1234567890", key = "u1" })), nil)
    end)

    spec.test("a world id never holds the separator, so no id of version 7 changes meaning", function(expect)
        expect.equal(subjectOf("plot-17"), { kind = "world", id = "plot-17" })
        expect.fails(function()
            idOf({ kind = "world", id = "slot/u1.s1" })
        end)
    end)
end
