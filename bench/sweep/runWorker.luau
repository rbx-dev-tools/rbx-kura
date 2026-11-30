-- The loop of a sweep worker (`lune run bench -- worker`). It reads "<scenario> <seed>" lines,
-- runs each seed under the limits of its options, and answers each with one line: the outcome
-- (`SweepFormat.OUTCOME_PREFIX`) or the failure (`SweepFormat.FAILED_PREFIX`, a `RunFailure` with
-- its numbers written exactly). It returns when its input ends, and after a failure: a run that
-- failed may have left the process in a poor state (a world abandoned in the middle, a heap at
-- its limit), so the sweep starts a fresh worker.
local AdapterTypes = require("../adapters/AdapterTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepFormat = require("./SweepFormat")
local SweepTypes = require("./SweepTypes")
local encodeOutcome = require("./encodeOutcome")
local failureOfRun = require("./failureOfRun")
local runSeed = require("./runSeed")
local scenarioNamed = require("../scenarios/scenarioNamed")
local serde = require("@lune/serde")
local withExactNumbers = require("../libraries/withExactNumbers")

local function runWorker(
    adapter: AdapterTypes.Adapter,
    options: ScenarioTypes.RunOptions,
    read: () -> string?,
    write: (line: string) -> ()
)
    local function fail(failure: SweepTypes.RunFailure)
        write(SweepFormat.FAILED_PREFIX .. serde.encode("json", withExactNumbers(failure)))
    end

    while true do
        local line = read()
        if line == nil or line == "" then
            return
        end
        local name, seedText = string.match(line, "^(%S+) (%d+)%s*$")
        local scenario = if name then scenarioNamed(name) else nil
        local seed = tonumber(seedText)
        if name == nil or scenario == nil or seed == nil then
            local message = `the worker cannot read "{line}"`
            fail({ kind = "runError", scenario = name or line, seed = seed or -1, message = message })
            return
        end
        local ok, outcome = pcall(runSeed, scenario, adapter, seed, options)
        if not ok then
            fail(failureOfRun(name, seed, outcome))
            return
        end
        write(SweepFormat.OUTCOME_PREFIX .. encodeOutcome(outcome))
    end
end

return runWorker
