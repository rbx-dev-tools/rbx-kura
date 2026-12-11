-- Runs the seeds 1 to `seeds` as a sweep does, each with its own scenario stream, and records the
-- choices an explored stream would have made of its draws: which explored case each seed met.
-- What tells how many of the cases of a story forty seeds play, and which.
local ExploreTypes = require("./ExploreTypes")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local createPrng = require("../sim/createPrng")
local createRecordingPrng = require("../sim/createRecordingPrng")
local safeRun = require("../../src/libraries/safeRun")

local function meetCases(seeds: number, runFor: (seed: number) -> ExploreTypes.RunWith): { ExploreTypes.SeedCase }
    local cases: { ExploreTypes.SeedCase } = {}
    for seed = 1, seeds do
        local choices: { SimTypes.Choice } = {}
        local random = createRecordingPrng(createPrng(seed, SimFormat.STREAM_SCENARIO).next, {}, choices)
        local verdict: ExploreTypes.Verdict = { breaches = {}, injections = 0 }
        local failure = safeRun(function()
            verdict = runFor(seed)(random)
        end)
        table.insert(cases, {
            seed = seed,
            choices = choices,
            breaches = verdict.breaches,
            injections = verdict.injections,
            failure = if failure ~= nil then failure.traceback else nil,
        })
    end
    return cases
end

return meetCases
