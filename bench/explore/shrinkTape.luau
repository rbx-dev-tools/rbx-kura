-- Shrinks the tape of a failing run: lowers one draw at a time toward 0, its smallest value, runs
-- the tape again and keeps the change while `breaches` still names `id`, until a whole pass lowers
-- nothing or `maxRuns` is spent. A draw that cannot go to 0 is halved toward it a few times
-- (`ExploreFormat.SHRINK_HALVINGS`). On a scripted story the shrunk tape says which draws matter:
-- the ones left above 0. The idea is sert's `sert.sim.vopr` and Hypothesis's (docs/bench.md).
local ExploreFormat = require("./ExploreFormat")
local ExploreTypes = require("./ExploreTypes")
local SimTypes = require("../sim/SimTypes")
local safeRun = require("../../src/libraries/safeRun")
local trimTape = require("./trimTape")

local function shrinkTape(
    tape: SimTypes.Tape,
    id: string,
    breaches: (tape: SimTypes.Tape) -> { string },
    maxRuns: number?
): ExploreTypes.Shrunk
    local budget = maxRuns or ExploreFormat.SHRINK_MAX_RUNS
    local best = trimTape(tape)
    local runs = 0
    local function holds(index: number, value: number): boolean
        local lowered = table.clone(best)
        lowered[index] = value
        local candidate = trimTape(lowered)
        runs += 1
        -- A candidate that throws (a run abandoned at its limits) is not the same failure.
        local found: { string } = {}
        safeRun(function()
            found = breaches(candidate)
        end)
        if table.find(found, id) ~= nil then
            best = candidate
            return true
        end
        return false
    end

    local changed = true
    while changed and runs < budget do
        changed = false
        local index = 1
        while index <= #best and runs < budget do
            local value = best[index]
            if value > 0 then
                if holds(index, 0) then
                    changed = true
                else
                    -- 0 does not fail: look between it and the value that does.
                    local low, high = 0, value
                    for _ = 1, ExploreFormat.SHRINK_HALVINGS do
                        local middle = math.floor((low + high) / 2)
                        if middle == low or runs >= budget then
                            break
                        end
                        if holds(index, middle) then
                            high = middle
                            changed = true
                        else
                            low = middle
                        end
                    end
                end
            end
            index += 1
        end
    end

    local lowered = 0
    for index, value in tape do
        if (best[index] or 0) < value then
            lowered += 1
        end
    end
    return { tape = best, lowered = lowered, runs = runs }
end

return shrinkTape
