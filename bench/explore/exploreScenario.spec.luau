local ExploreTypes = require("./ExploreTypes")
local SimTypes = require("../sim/SimTypes")
local SpecTypes = require("../spec/SpecTypes")
local choiceText = require("./choiceText")
local createReplayPrng = require("../sim/createReplayPrng")
local exploreScenario = require("./exploreScenario")
local formatExplore = require("./formatExplore")
local nextPrefix = require("./nextPrefix")

-- A story of three injections: the second also draws whether to fire, the third throws. It breaches
-- `T2` when the second fires, and records an injection except when it does not fire.
local function story(random: SimTypes.Prng): ExploreTypes.Verdict
    random.range(20, 120)
    local injection = random.integer(1, 3)
    random.integer(1, 100)
    if injection == 2 then
        local fires = random.chance(0.4)
        return { breaches = if fires then { "T2" } else {}, injections = if fires then 1 else 0 }
    elseif injection == 3 then
        error("the story threw")
    end
    return { breaches = {}, injections = 1 }
end

return function(spec: SpecTypes.Spec)
    spec.test("the next prefix moves the last choice with a value left", function(expect)
        local choices: { SimTypes.Choice } = {
            { value = 0, width = 3 },
            { value = 1, width = 2 },
        }
        expect.equal(nextPrefix(choices), { { value = 1, width = 3 } }, "the second is spent")
        expect.equal(nextPrefix({ { value = 2, width = 3 } }), nil, "nothing left")
    end)

    spec.test("every combination is run once, depth first", function(expect)
        local report = exploreScenario(story)
        local seen: { string } = {}
        for _, run in report.runs do
            table.insert(seen, choiceText(run.choices))
        end
        expect.equal(seen, { "[0]", "[1 0]", "[1 1]", "[2]" }, "the runs")
        expect.truthy(report.complete, "complete")
        expect.equal(report.runs[3].breaches, { "T2" }, "the breach and its choices")
        expect.truthy(report.runs[4].failure ~= nil, "the run that threw")
        local text = formatExplore("story", report)
        expect.truthy(string.find(text, "run 3 [1 1]: T2", 1, true) ~= nil, "the breach is listed")
        expect.truthy(string.find(text, "never reached): 2", 1, true) ~= nil, "two runs drew one choice less")
        expect.truthy(string.find(text, "other runs had one): 1\n  run 2 [1 0]", 1, true) ~= nil, "no injection")
    end)

    spec.test("the report tells which explored cases the seeds met", function(expect)
        local report = exploreScenario(story)
        local text = formatExplore("story", report, {
            {
                seed = 1,
                choices = { { value = 1, width = 3 }, { value = 1, width = 2 } },
                breaches = { "T2" },
                injections = 1,
            },
            { seed = 2, choices = { { value = 0, width = 3 } }, breaches = {}, injections = 1 },
            { seed = 3, choices = { { value = 0, width = 3 } }, breaches = {}, injections = 0 },
            { seed = 4, choices = { { value = 5, width = 9 } }, breaches = {}, injections = 1 },
        })
        expect.truthy(string.find(text, "met 2 of the 4 explored cases, 1 seeds", 1, true) ~= nil, "met")
        expect.truthy(string.find(text, "no seed met: 2\n  [1 0] [2]", 1, true) ~= nil, "not met")
        expect.truthy(string.find(text, "no injection fired: 1\n  seed 3 [0]", 1, true) ~= nil, "silent seed")
        expect.truthy(string.find(text, "threw: 1\n  seed 1 [1 1]: T2", 1, true) ~= nil, "breached seed")
    end)

    spec.test("the tape of an explored run replays it", function(expect)
        local report = exploreScenario(story)
        local verdict = story(createReplayPrng(report.runs[3].tape))
        expect.equal(verdict.breaches, { "T2" }, "the same breach")
    end)

    spec.test("the bounds stop the walk", function(expect)
        local report = exploreScenario(story, { maxRuns = 2 })
        expect.equal(#report.runs, 2, "two runs")
        expect.truthy(not report.complete, "not complete")
        local shallow = exploreScenario(story, { maxChoices = 1 })
        expect.equal(#shallow.runs, 3, "the chance is not enumerated")
        expect.truthy(shallow.truncated, "truncated")
    end)
end
