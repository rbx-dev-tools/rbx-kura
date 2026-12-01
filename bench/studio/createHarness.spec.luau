-- The Studio scenarios on the memory world, played as the runner plays them in Studio: the same
-- harness, the same phases, with players a fake engine makes join and leave. A scenario that
-- fails here fails in Studio for a reason of its own, not of the engine.
local SpecTypes = require("../spec/SpecTypes")
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local TestingTypes = require("../../src/testing/TestingTypes")
local arriveFromTeleport = require("./arriveFromTeleport")
local createFakeEngine = require("./createFakeEngine")
local createHarness = require("./createHarness")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local findVerdictLine = require("./findVerdictLine")
local serde = require("@lune/serde")
local studioScenarios = require("./studioScenarios")

local RUN = "spec1"
local STEP_SECONDS = 0.25
local MAX_STEPS = 800

-- A verdict decoded from JSON, read by field name and checked by each test: its shape is the
-- harness's, which a JSON decode cannot give Luau.
type Verdict = { [string]: any } -- any: decoded JSON whose fields Luau cannot know

type Played = {
    harness: StudioTypes.Harness,
    fake: StudioTypes.FakeEngine,
    world: TestingTypes.MemoryWorld,
    phase: (scenario: string, phase: string) -> Verdict,
    advance: (seconds: number) -> (),
}

local function encode(value: unknown): string
    return serde.encode("json", value)
end

-- A server of one place, over `world` when given: two servers of two places, or of two
-- playtests, then share their data stores.
local function play(players: { number }, over: TestingTypes.MemoryWorld?, serverName: string?, run: string?): Played
    local world = over or createMemoryWorld({ encode = encode })
    local fake = createFakeEngine(world, serverName or "studio")
    for _, id in players do
        fake.join(id)
    end
    local harness = createHarness(fake.engine, studioScenarios)
    harness.configure(run or RUN, nil)
    local function phase(scenario: string, name: string): Verdict
        assert(harness.start(scenario, name) == "started", `{scenario}/{name} did not start`)
        local steps = 0
        while not harness.finished(scenario, name) and steps < MAX_STEPS do
            world.advance(STEP_SECONDS)
            steps += 1
        end
        local text = harness.result(scenario, name)
        assert(text ~= nil, `{scenario}/{name} did not end`)
        local verdict: Verdict = serde.decode("json", text)
        return verdict
    end
    return { harness = harness, fake = fake, world = world, phase = phase, advance = world.advance }
end

return function(spec: SpecTypes.Spec)
    spec.test("rejoin: data kept through a leave and a new visit", function(expect)
        local played = play({ -1, -2 })
        expect.equal(played.phase("rejoin", "change").ok, true, "change")
        played.fake.leave(-1)
        played.fake.leave(-2)
        expect.equal(played.phase("rejoin", "left").ok, true, "left")
        played.fake.join(-3)
        played.fake.join(-4)
        local back = played.phase("rejoin", "back")
        expect.equal(back.ok, true, back.detail)
    end)

    spec.test("slowLeave: the release follows the save in flight", function(expect)
        local played = play({ -1 })
        expect.equal(played.phase("slowLeave", "change").ok, true, "change")
        -- A client leaving a Studio playtest is removed about 10 s after the request.
        played.advance(11)
        played.fake.leave(-1)
        local left = played.phase("slowLeave", "left")
        expect.equal(left.ok, true, left.detail)
        expect.equal(left.facts.saveOutcome, "Saved")
    end)

    spec.test("closeSaves: BindToClose releases every record with its data", function(expect)
        local played = play({ -1, -2, -3 })
        expect.equal(played.phase("closeSaves", "change").ok, true, "change")
        played.fake.close()
        local line: string? = nil
        local steps = 0
        while line == nil and steps < MAX_STEPS do
            played.advance(STEP_SECONDS)
            line = findVerdictLine(table.concat(played.fake.lines, "\n"), RUN, "closeSaves", "close")
            steps += 1
        end
        expect.truthy(line, "the close verdict was reported")
        local verdict: Verdict = serde.decode("json", line or "{}")
        expect.equal(verdict.ok, true, verdict.detail)
    end)

    spec.test("crowd: four loads at once, four records", function(expect)
        local played = play({ -1, -2, -3, -4 })
        local load = played.phase("crowd", "load")
        expect.equal(load.ok, true, load.detail)
        expect.equal(load.facts.players, 4)
    end)

    spec.test("devChecks: both bugs caught with the game's stack", function(expect)
        local played = play({ -1 })
        local catch = played.phase("devChecks", "catch")
        expect.equal(catch.ok, true, catch.detail)
        expect.equal(catch.facts.freezeForcedInStudio, true, "freezeValues = false is ignored in Studio (C4)")
    end)

    spec.test("clientView: the server phase passes", function(expect)
        local view = play({ -1, -2 })
        expect.equal(view.phase("clientView", "seed").ok, true, "seed")
    end)

    spec.test("teleport: a failed send keeps the player here, a real one arrives at once", function(expect)
        -- The runner configures each scenario with the run id, "-" and the scenario.
        local departure = play({ -1 }, nil, nil, `{RUN}-teleport`)
        local refused = departure.phase("teleport", "refused")
        expect.equal(refused.ok, true, refused.detail)
        expect.equal(refused.facts.answer, "SendFailed")
        local sent = departure.phase("teleport", "send")
        expect.equal(sent.ok, true, sent.detail)
        local log = table.concat(departure.fake.lines, "\n")
        local sentLine = findVerdictLine(log, `{RUN}-teleport`, "teleport", "sent")
        expect.truthy(sentLine, "the departure reported the send before the player left")
        local teleport = departure.fake.teleported[#departure.fake.teleported]
        expect.equal(teleport.placeId, 1234567891, "sent to the other place")
        expect.equal(teleport.data.studioRun, `{RUN}-teleport`)

        -- The arrival place: a server of its own over the same data stores, configured by nobody.
        local fake = createFakeEngine(departure.world, "arrival")
        arriveFromTeleport(fake.engine, createHarness(fake.engine, studioScenarios))
        fake.join(-1, teleport.data)
        local line: string? = nil
        local steps = 0
        while line == nil and steps < MAX_STEPS do
            departure.advance(STEP_SECONDS)
            line = findVerdictLine(table.concat(fake.lines, "\n"), `{RUN}-teleport`, "teleport", "arrive")
            steps += 1
        end
        expect.truthy(line, "the arrival reported its verdict")
        local arrived: Verdict = serde.decode("json", line or "{}")
        expect.equal(arrived.ok, true, arrived.detail)
        expect.equal(arrived.facts.balance, StudioFormat.TELEPORT_BALANCE)
    end)

    spec.test("teleport: a plain join does not make an arrival", function(expect)
        local fake = createFakeEngine(createMemoryWorld({ encode = encode }), "arrival")
        local harness = createHarness(fake.engine, studioScenarios)
        arriveFromTeleport(fake.engine, harness)
        fake.join(-1, nil)
        expect.equal(harness.start("teleport", "arrive"), "unconfigured")
    end)

    spec.test("returnVisit: the data of a stopped playtest is found by the next", function(expect)
        local first = play({ -1 })
        expect.equal(first.phase("returnVisit", "change").ok, true, "change")
        first.fake.close()
        first.advance(30)
        local second = play({ -1 }, first.world, "again")
        local back = second.phase("returnVisit", "back")
        expect.equal(back.ok, true, back.detail)
    end)
    spec.test("an unknown phase fails at once", function(expect)
        local played = play({})
        expect.equal(played.harness.start("rejoin", "nothing"), "unknown")
        expect.truthy(played.harness.finished("rejoin", "nothing"))
    end)
end
