-- The naming function and its inverse (requirements N1, N3): a table of contexts, round trips
-- with a global and a scoped user id, the store name used as is and every other store derived
-- from it, and a store name too long for its longest derived name refused at creation.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local buildName = require("./buildName")
local buildSessionId = require("./buildSessionId")
local checkDerivedNames = require("./checkDerivedNames")
local nameRecord = require("./nameRecord")
local parseName = require("./parseName")
local parseSessionId = require("./parseSessionId")
local resolveContext = require("./resolveContext")

type Case = { context: NamingTypes.Context, kind: string, subject: NamingTypes.Subject?, store: string, key: string }

local CASES: { Case } = {
    {
        context = { storeName = "PlayerData" },
        kind = "player",
        subject = { kind = "player", userId = 1234567890 },
        store = "PlayerData",
        key = "u1234567890",
    },
    {
        -- A scoped user id is a number too, and a larger one.
        context = { storeName = "PlayerData-studio", tester = "fresh2" },
        kind = "player",
        subject = { kind = "player", userId = 9007199254740991 },
        store = "PlayerData-studio",
        key = "u9007199254740991.tfresh2",
    },
    {
        context = { storeName = "Plots_1234567890" },
        kind = "world",
        subject = { kind = "world", id = "plot-17" },
        store = "Plots_1234567890.world",
        key = "wplot-17",
    },
    {
        context = { storeName = "mygame" },
        -- A store of the instance that names no subject: the switches (X1).
        kind = "switches",
        subject = nil,
        store = "mygame.switches",
        key = "",
    },
    {
        context = { storeName = "mygame", tester = "qa" },
        kind = "own",
        subject = { kind = "slot", userId = 1234567890, slot = "main" },
        store = "mygame.own.tqa.u1234567890",
        key = "smain",
    },
}

return function(spec: SpecTypes.Spec)
    spec.test("every context builds its name and reads back", function(expect)
        for _, case in CASES do
            local name = buildName(case.context, case.kind, case.subject, false)
            expect.equal(name, { store = case.store, key = case.key })
            local context, kind, subject = parseName(name)
            expect.equal(context, case.context, case.store)
            expect.equal(kind, case.kind)
            expect.equal(subject, case.subject)
        end
    end)

    spec.test("the manifest is one fixed store, whatever the store name", function(expect)
        local fixed = { store = "kura.manifest", key = "manifest" }
        expect.equal(buildName({ storeName = "PlayerData" }, "manifest", nil, false), fixed)
        expect.equal(buildName({ storeName = "PlayerData-studio" }, "manifest", nil, true), fixed)
        expect.equal(buildName({ storeName = "Settings" }, "manifest", nil, false), fixed)
    end)

    spec.test("an id is a player when a number and a world record when a string", function(expect)
        local context: NamingTypes.Context = { storeName = "mygame" }
        expect.equal(nameRecord(context, 1234567890, false), { store = "mygame", key = "u1234567890" })
        expect.equal(nameRecord(context, "plot-17", false), { store = "mygame.world", key = "wplot-17" })
    end)

    spec.test("the store name is used as is, required, with no environment of its own", function(expect)
        expect.equal(resolveContext("PlayerData", nil, nil), { storeName = "PlayerData", testers = nil })
        expect.equal(resolveContext("PlayerData-studio", nil, nil).storeName, "PlayerData-studio")
        expect.fails(function()
            resolveContext(nil, nil, nil)
        end, "no store name")
        expect.fails(function()
            resolveContext("my.game", nil, nil)
        end, "a separator in the store name")
        expect.fails(function()
            resolveContext("mygame", nil, 2)
        end, "acknowledgedReset names a store name")
    end)

    spec.test("a store name too long for its longest derived name is refused at creation", function(expect)
        -- `<storeName>.quarantine` is the longest store the core derives without kinds: 39
        -- characters fit (`checkDerivedNames.spec` covers the own store and chosen names).
        local fits = string.rep("g", 39)
        checkDerivedNames(resolveContext(fits, nil, nil), false)
        expect.fails(function()
            checkDerivedNames(resolveContext(string.rep("g", 40), nil, nil), false)
        end, "40 characters and .quarantine pass 50")
        expect.fails(function()
            buildName({ storeName = string.rep("g", 51) }, "player", nil, false)
        end, "over 50 characters")
    end)

    spec.test("the testers override keeps only the tester name", function(expect)
        local context = resolveContext("mygame", { [1234567890] = { tester = "qa" } }, nil)
        expect.equal(nameRecord(context, 1234567890, false), { store = "mygame", key = "u1234567890.tqa" })
        expect.fails(function()
            resolveContext("mygame", { [1234567890] = { dataVersion = 2 } }, nil)
        end, "a data version is no override")
    end)

    spec.test("a Studio test player has a negative user id, in Studio only", function(expect)
        local studio: NamingTypes.Context = { storeName = "mygame" }
        local player: NamingTypes.Subject = { kind = "player", userId = -2 }
        local name = buildName(studio, "player", player, true)
        expect.equal(name, { store = "mygame", key = "u-2" })
        local context, _, subject = parseName(name)
        expect.equal(context, studio)
        expect.equal(subject, player)
        expect.fails(function()
            buildName(studio, "player", player, false)
        end, "a negative id outside Studio")
        expect.equal((parseName({ store = "mygame", key = "u-0" })), nil)
        expect.equal((parseName({ store = "mygame", key = "u-02" })), nil)
    end)

    spec.test("a name that could not have been built is refused both ways", function(expect)
        expect.fails(function()
            buildName({ storeName = "my.game" }, "player", nil, false)
        end, "a separator in a part")
        expect.equal((parseName({ store = "mygame.player", key = "u1" })), nil)
        expect.equal((parseName({ store = "mygame.world.x", key = "w1" })), nil)
        expect.equal((parseName({ store = "mygame", key = "x1" })), nil)
        expect.equal((parseName({ store = "mygame", key = "u01" })), nil)
    end)

    spec.test("a session id names its server and its load", function(expect)
        local id = buildSessionId("8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20", 12)
        expect.equal(id, "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20#12")
        local jobId, load = parseSessionId(id)
        expect.equal(jobId, "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20")
        expect.equal(load, 12)
        expect.equal((parseSessionId("no-separator")), nil)
    end)
end
