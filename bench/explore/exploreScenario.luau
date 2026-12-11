-- Runs a scenario once for every combination of its own small draws, depth first: each run takes
-- the choices of a prefix, then the first value of every choice past it (`createTapePrng`), and the
-- next prefix moves the last choice that has a value left (`nextPrefix`). The timings stay those
-- of one seed: the seven other streams are seeded. What is covered is every injection point of
-- the story, not every interleaving. The loop is sert's `sert.sim.explore` (docs/bench.md), with
-- neither its coarse latencies nor its pruning by world state.
local ExploreFormat = require("./ExploreFormat")
local ExploreTypes = require("./ExploreTypes")
local SimTypes = require("../sim/SimTypes")
local createTapePrng = require("../sim/createTapePrng")
local nextPrefix = require("./nextPrefix")
local safeRun = require("../../src/libraries/safeRun")

local function exploreScenario(runWith: ExploreTypes.RunWith, limits: ExploreTypes.Limits?): ExploreTypes.Report
    local maxRuns = if limits and limits.maxRuns then limits.maxRuns else ExploreFormat.MAX_RUNS
    local maxChoices = if limits and limits.maxChoices then limits.maxChoices else ExploreFormat.MAX_CHOICES
    local report: ExploreTypes.Report = { runs = {}, complete = false, truncated = false }
    local prefix: { SimTypes.Choice } = {}
    while #report.runs < maxRuns do
        local choices: { SimTypes.Choice } = {}
        local tape: SimTypes.Tape = {}
        local random = createTapePrng(function(width: number): number
            local index = #choices + 1
            if index > maxChoices then
                -- Past the bound the choice is not enumerated: one value, the first.
                report.truncated = true
                table.insert(choices, { value = 0, width = 1 })
                return 0
            end
            local planned = prefix[index]
            -- A run depends on its seed and its choices only, so a prefix meets the same widths.
            local value = if planned ~= nil then math.min(planned.value, width - 1) else 0
            table.insert(choices, { value = value, width = width })
            return value
        end, tape)
        local verdict: ExploreTypes.Verdict = { breaches = {}, injections = 0 }
        local failure = safeRun(function()
            verdict = runWith(random)
        end)
        table.insert(report.runs, {
            index = #report.runs + 1,
            choices = choices,
            tape = tape,
            breaches = verdict.breaches,
            injections = verdict.injections,
            failure = if failure ~= nil then failure.traceback else nil,
        })
        local following = nextPrefix(choices)
        if following == nil then
            report.complete = true
            break
        end
        prefix = following
    end
    return report
end

return exploreScenario
