-- The median, quartiles and extremes of a list of round values (not changed). An empty list gives
-- zeros.
local ImmutTypes = require("../ImmutTypes")

local function summarize(values: { number }): ImmutTypes.Timing
    local sorted = table.clone(values)
    table.sort(sorted)
    local count = #sorted
    if count == 0 then
        return { median = 0, low = 0, high = 0, q1 = 0, q3 = 0 }
    end
    local function at(share: number): number
        local position = 1 + (count - 1) * share
        local below = math.floor(position)
        local above = math.min(count, below + 1)
        return sorted[below] + (sorted[above] - sorted[below]) * (position - below)
    end
    return { median = at(0.5), low = sorted[1], high = sorted[count], q1 = at(0.25), q3 = at(0.75) }
end

return summarize
