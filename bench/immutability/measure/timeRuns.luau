-- Times a runner on one old value: `rounds` rounds of `batch` runs, each run from the same old
-- value; gives the median, lowest and highest round in microseconds per run. Luau has no way to
-- force a collection (`collectgarbage` only counts), so a round pays for the garbage it makes.
local ImmutTypes = require("../ImmutTypes")

local function timeRuns<T>(
    runner: ImmutTypes.Runner<T>,
    old: T,
    targets: ImmutTypes.Targets,
    batch: number,
    rounds: number
): ImmutTypes.Timing
    local stats: ImmutTypes.Stats = { transient = 0 }
    local results: { number } = {}
    for _ = 1, rounds do
        local started = os.clock()
        for _ = 1, batch do
            runner(old, targets, stats)
        end
        table.insert(results, (os.clock() - started) / batch * 1e6)
    end
    table.sort(results)
    return { median = results[(#results + 1) // 2], low = results[1], high = results[#results] }
end

return timeRuns
