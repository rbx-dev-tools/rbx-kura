-- The naming function and its inverse (requirements N1, N3): a table of contexts, round trips
-- with a global and a scoped user id, and Studio refused on production.
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local buildName = require("./buildName")
local buildSessionId = require("./buildSessionId")
local nameRecord = require("./nameRecord")
local parseName = require("./parseName")
local parseSessionId = require("./parseSessionId")
local resolveContext = require("./resolveContext")

local function contextIn(environment: NamingTypes.Environment): NamingTypes.Context
    return { game = "mygame", environment = environment, dataVersion = 7 }
end

type Case = { context: NamingTypes.Context, kind: string, subject: NamingTypes.Subject?, store: string, key: string }

local CASES: { Case } = {
    {
        context = { game = "mygame", environment = "production", dataVersion = 1 },
        kind = "player",
        subject = { kind = "player", userId = 1234567890 },
        store = "mygame.player.prod.v1",
        key = "u1234567890",
    },
    {
        -- A scoped user id is a number too, and a larger one.
        context = { game = "mygame", environment = "staging", dataVersion = 12, tester = "fresh2" },
        kind = "player",
        subject = { kind = "player", userId = 9007199254740991 },
        store = "mygame.player.staging.v12",
        key = "u9007199254740991.tfresh2",
    },
    {
        context = { game = "mygame", environment = "test", dataVersion = 1, place = 1234567890, testRun = "20261130a" },
        kind = "world",
        subject = { kind = "world", id = "plot-17" },
        store = "mygame.world.test.v1.p1234567890.r20261130a",
        key = "wplot-17",
    },
    {
        context = { game = "mygame", environment = "studio", dataVersion = 3 },
        -- A store of the environment that names no subject: the switches (X1).
        kind = "switches",
        subject = nil,
        store = "mygame.switches.studio.v3",
        key = "",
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

    spec.test("the manifest is one store per game, whatever the environment and the version", function(expect)
        local fixed = { store = "mygame.manifest", key = "manifest" }
        expect.equal(buildName(contextIn("production"), "manifest", nil, false), fixed)
        expect.equal(buildName(contextIn("staging"), "manifest", nil, false), fixed)
        expect.equal(buildName(contextIn("test"), "manifest", nil, false), fixed)
        expect.equal(buildName(contextIn("studio"), "manifest", nil, false), fixed)
    end)

    spec.test("an id is a player when a number and a world record when a string", function(expect)
        local context: NamingTypes.Context = { game = "mygame", environment = "test", dataVersion = 1 }
        expect.equal(nameRecord(context, 1234567890, false), { store = "mygame.player.test.v1", key = "u1234567890" })
        expect.equal(nameRecord(context, "plot-17", false), { store = "mygame.world.test.v1", key = "wplot-17" })
    end)

    spec.test("Studio never touches production, whatever the configuration says", function(expect)
        local production: NamingTypes.Context = { game = "mygame", environment = "production", dataVersion = 1 }
        expect.fails(function()
            buildName(production, "player", { kind = "player", userId = 1234567890 }, true)
        end)
        expect.fails(function()
            resolveContext({ game = "mygame", dataVersion = 1, environment = "production" }, true)
        end)
        expect.equal(resolveContext({ game = "mygame", dataVersion = 1 }, true).environment, "studio")
        expect.equal(resolveContext({ game = "mygame", dataVersion = 1 }, false).environment, "production")
    end)

    spec.test("a Studio test player has a negative user id, in the studio environment only", function(expect)
        local studio: NamingTypes.Context = { game = "mygame", environment = "studio", dataVersion = 1 }
        local player: NamingTypes.Subject = { kind = "player", userId = -2 }
        local name = buildName(studio, "player", player, true)
        expect.equal(name, { store = "mygame.player.studio.v1", key = "u-2" })
        local context, _, subject = parseName(name)
        expect.equal(context, studio)
        expect.equal(subject, player)
        local test: NamingTypes.Context = { game = "mygame", environment = "test", dataVersion = 1 }
        expect.fails(function()
            buildName(test, "player", player, false)
        end, "a negative id outside Studio")
        expect.equal((parseName({ store = "mygame.player.test.v1", key = "u-2" })), nil)
        expect.equal((parseName({ store = "mygame.player.studio.v1", key = "u-0" })), nil)
        expect.equal((parseName({ store = "mygame.player.studio.v1", key = "u-02" })), nil)
    end)

    spec.test("a name that could not have been built is refused both ways", function(expect)
        local context: NamingTypes.Context = { game = "my.game", environment = "test", dataVersion = 1 }
        expect.fails(function()
            buildName(context, "player", nil, false)
        end, "a separator in a part")
        expect.fails(function()
            local long: NamingTypes.Context = { game = string.rep("g", 45), environment = "test", dataVersion = 1 }
            buildName(long, "player", nil, false)
        end, "over 50 characters")
        expect.equal((parseName({ store = "mygame.player.live.v1", key = "u1" })), nil)
        expect.equal((parseName({ store = "mygame.player.test.v1", key = "x1" })), nil)
        expect.equal((parseName({ store = "mygame.player.test.v01", key = "u1" })), nil)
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
