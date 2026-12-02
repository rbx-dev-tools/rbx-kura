-- How many data store writes of the core's sessions carry no change (docs/bench.md, "Empty
-- renewals"). Run it from the repository root:
--
--   lune run renewals -- <seeds> <scenario> [<scenario> ...]
--
-- Runs the seeds 1 to <seeds> of each scenario on the `playerdata` adapter, in this process, and
-- prints for each run and each scenario: the writes of the sessions by what they carried, per
-- player and per minute of held session, and the share that change no slice (`saves.empty`). A
-- heartbeat that renews the lease elsewhere would save the empty writes and no other.
local SweepTypes = require("../bench/sweep/SweepTypes")
local adapterFactories = require("../bench/adapters/adapterFactories")
local countSaves = require("../bench/sweep/countSaves")
local process = require("@lune/process")
local runScenario = require("../bench/scenarios/runScenario")
local scenarioNamed = require("../bench/scenarios/scenarioNamed")
local stdio = require("@lune/stdio")

local arguments: { string } = {}
for _, argument in process.args do
    if argument ~= "--" then
        table.insert(arguments, argument)
    end
end
local seeds = tonumber(arguments[1])
if seeds == nil or #arguments < 2 then
    stdio.write("usage: lune run renewals -- <seeds> <scenario> [<scenario> ...]\n")
    process.exit(2)
end

local function line(label: string, tally: SweepTypes.SaveTally)
    local writes = tally.empty + tally.changed + tally.asked + tally.release
    local minutes = tally.sessionMinutes
    local function perMinute(count: number): number
        return if minutes > 0 then count / minutes else 0
    end
    stdio.write(
        string.format(
            "%-30s writes %6d (empty %6d, renewal changed %5d, asked %5d, release %4d)  player-min %7.1f  "
                .. "per player-min: writes %5.2f, empty %5.2f  empty share %5.1f %%\n",
            label,
            writes,
            tally.empty,
            tally.changed,
            tally.asked,
            tally.release,
            minutes,
            perMinute(writes),
            perMinute(tally.empty),
            if writes > 0 then tally.empty / writes * 100 else 0
        )
    )
end

for index = 2, #arguments do
    local scenario = scenarioNamed(arguments[index])
    if scenario == nil then
        stdio.write(`no scenario named {arguments[index]}\n`)
        process.exit(2)
        return
    end
    local all: SweepTypes.SaveTally = { empty = 0, changed = 0, asked = 0, release = 0, sessionMinutes = 0 }
    for seed = 1, seeds or 0 do
        local result = runScenario(scenario, adapterFactories.playerdata(), seed)
        if not result.applicable then
            stdio.write(`{scenario.name}: not applicable, the core has no {result.missing or "?"}\n`)
            break
        end
        local tally = countSaves(result)
        line(`{scenario.name} seed {seed}`, tally)
        all.empty += tally.empty
        all.changed += tally.changed
        all.asked += tally.asked
        all.release += tally.release
        all.sessionMinutes += tally.sessionMinutes
    end
    line(`{scenario.name} all`, all)
end
process.exit(0)
