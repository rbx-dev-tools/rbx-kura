-- The loop of a sweep worker (`lune run bench -- worker`). It reads "<scenario> <seed>" lines,
-- runs each seed under the limits of its options, and answers each with one line: the outcome
-- (`SweepFormat.OUTCOME_PREFIX`) or the failure (`SweepFormat.FAILED_PREFIX`). It returns when its
-- input ends, and after a failure: a run that failed may have left the process in a poor state
-- (a world abandoned in the middle, a heap at its limit), so the sweep starts a fresh worker.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepFormat = require("./SweepFormat")
local encodeOutcome = require("./encodeOutcome")
local runSeed = require("./runSeed")
local scenarios = require("../scenarios/scenarios")
local serde = require("@lune/serde")

local function runWorker(
    adapter: AdapterTypes.Adapter,
    options: ScenarioTypes.RunOptions,
    read: () -> string?,
    write: (line: string) -> ()
)
    local byName: { [string]: ScenarioTypes.Scenario } = {}
    for _, scenario in scenarios do
        byName[scenario.name] = scenario
    end
    local function fail(scenario: string, seed: string, message: string)
        local failure = { scenario = scenario, seed = seed, message = message }
        write(SweepFormat.FAILED_PREFIX .. serde.encode("json", failure))
    end

    while true do
        local line = read()
        if line == nil or line == "" then
            return
        end
        local name, seedText = string.match(line, "^(%S+) (%d+)%s*$")
        local scenario = if name then byName[name] else nil
        local seed = tonumber(seedText)
        if name == nil or seedText == nil or scenario == nil or seed == nil then
            fail(name or line, seedText or "?", `the worker cannot read "{line}"`)
            return
        end
        local ok, outcome = pcall(runSeed, scenario, adapter, seed, options)
        if not ok then
            fail(name, seedText, tostring(outcome))
            return
        end
        write(SweepFormat.OUTCOME_PREFIX .. encodeOutcome(outcome))
    end
end

return runWorker
