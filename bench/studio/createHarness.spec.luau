-- The Studio scenarios on the memory world, played as the runner plays them in Studio: the same
-- harness, the same phases, with players a fake engine makes join and leave. A scenario that
-- fails here fails in Studio for a reason of its own, not of the engine.
local SpecTypes = require("../spec/SpecTypes")
local StudioTypes = require("./StudioTypes")
local createFakeEngine = require("./createFakeEngine")
local createHarness = require("./createHarness")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local findVerdictLine = require("./findVerdictLine")
local serde = require("@lune/serde")
local studioScenarios = require("./studioScenarios")

local RUN = "spec1"
local STEP_SECONDS = 0.25
local MAX_STEPS = 800

type Played = {
    harness: StudioTypes.Harness,
    fake: StudioTypes.FakeEngine,
    phase: (scenario: string, phase: string) -> { [string]: any },
    advance: (seconds: number) -> (),
}

local function encode(value: unknown): string
    return serde.encode("json", value)
end

local function play(players: { number }): Played
    local world = createMemoryWorld({ encode = encode })
    local fake = createFakeEngine(world)
    for _, id in players do
        fake.join(id)
    end
    local harness = createHarness(fake.engine, studioScenarios)
    harness.configure(RUN, nil)
    local function phase(scenario: string, name: string): { [string]: any }
        assert(harness.start(scenario, name) == "started", `{scenario}/{name} did not start`)
        local steps = 0
        while not harness.finished(scenario, name) and steps < MAX_STEPS do
            world.advance(STEP_SECONDS)
            steps += 1
        end
        local text = harness.result(scenario, name)
        assert(text ~= nil, `{scenario}/{name} did not end`)
        -- The verdict is JSON the spec reads back; its fields are checked below.
        local verdict: { [string]: any } = serde.decode("json", text)
        return verdict
    end
    return { harness = harness, fake = fake, phase = phase, advance = world.advance }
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
        local verdict: { [string]: any } = serde.decode("json", line or "{}")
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
    end)

    spec.test("clientView and teleport: the server phases pass", function(expect)
        local view = play({ -1, -2 })
        expect.equal(view.phase("clientView", "seed").ok, true, "seed")
        local moved = play({ -1 }).phase("teleport", "handoff")
        expect.equal(moved.ok, true, moved.detail)
    end)

    spec.test("an unknown phase fails at once", function(expect)
        local played = play({})
        expect.equal(played.harness.start("rejoin", "nothing"), "unknown")
        expect.truthy(played.harness.finished("rejoin", "nothing"))
    end)
end
