-- How one source compares with another, option by option: the geometric mean over every timed row
-- of the ratio of their medians, and its smallest and largest value. Under 1, `other` is faster.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local collectCells = require("./collectCells")
local summarize = require("../measure/summarize")

local function two(value: number): string
    return string.format("%.2f", value)
end

local function formatRatioTable(base: ImmutTypes.Source, other: ImmutTypes.Source): { string }
    local _, baseCells = collectCells(base)
    local rows, otherCells = collectCells(other)
    local lines = {
        `| {other.label} over {base.label} | mean ratio | smallest | largest | rows |`,
        "|---|---|---|---|---|",
    }
    for _, option in ImmutFormat.TIMED_OPTIONS do
        local logSum, count = 0, 0
        local low: number = math.huge
        local high: number = 0
        for _, row in rows do
            local mine, theirs = otherCells[row][option], baseCells[row] and baseCells[row][option]
            if mine == nil or theirs == nil then
                continue
            end
            local top, bottom = summarize(mine.rounds).median, summarize(theirs.rounds).median
            if top > 0 and bottom > 0 then
                local ratio = top / bottom
                logSum += math.log(ratio)
                count += 1
                low = math.min(low, ratio)
                high = math.max(high, ratio)
            end
        end
        if count > 0 then
            local mean = math.exp(logSum / count)
            table.insert(lines, `| {option} | {two(mean)} | {two(low)} | {two(high)} | {count} |`)
        end
    end
    return lines
end

return formatRatioTable
