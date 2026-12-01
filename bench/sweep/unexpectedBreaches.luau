-- The breaches of a sweep that the list of expected breaches (`ExpectedBreachFormat`) does not
-- hold for this adapter, in the order of the summaries and then of the requirement ids: what
-- `sweep --expected` fails on. A breach outside the mode of the library (C3) is never one: it is
-- not in `violations`. The core of this repository has no entry in the list, so every breach of a
-- stated requirement on it is unexpected.
local ExpectedBreachFormat = require("./ExpectedBreachFormat")
local SweepTypes = require("./SweepTypes")
local sortedKeys = require("../game/sortedKeys")

local function unexpectedBreaches(
    adapterName: string,
    summaries: { SweepTypes.ScenarioSummary }
): { SweepTypes.UnexpectedBreach }
    local expected = ExpectedBreachFormat.BREACHES[adapterName] or {}
    local found: { SweepTypes.UnexpectedBreach } = {}
    for _, summary in summaries do
        local listed = expected[summary.scenario] or {}
        for _, requirement in sortedKeys(summary.violations) do
            if table.find(listed, requirement) == nil then
                local seeds: { number } = summary.failingSeeds[requirement] or {}
                local breach: SweepTypes.UnexpectedBreach =
                    { scenario = summary.scenario, requirement = requirement, seeds = seeds }
                table.insert(found, breach)
            end
        end
    end
    return found
end

return unexpectedBreaches
