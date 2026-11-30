-- The time of one operation for one source: a row per slice and operation, a column per timed
-- option. A cell is the median of the pooled rounds in microseconds, with half the interquartile
-- range as a share of the median. When several tasks (servers) ran, a line under the table gives
-- how far apart their medians were.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local collectCells = require("./collectCells")
local formatMicros = require("./formatMicros")
local summarize = require("../measure/summarize")

local function formatTimeTable(source: ImmutTypes.Source): { string }
    local rows, cells = collectCells(source)
    local lines = {
        `| {source.label}: slice, operation | {table.concat(ImmutFormat.TIMED_OPTIONS, " | ")} |`,
        "|---|" .. string.rep("---|", #ImmutFormat.TIMED_OPTIONS),
    }
    local ratios: { number } = {}
    local widest, widestAt = 1, "-"
    for _, row in rows do
        local texts: { string } = {}
        local timed = false
        for _, option in ImmutFormat.TIMED_OPTIONS do
            local cell = cells[row][option]
            if cell == nil then
                table.insert(texts, "-")
                continue
            end
            timed = true
            local spread = summarize(cell.rounds)
            local share = if spread.median > 0 then (spread.q3 - spread.q1) / 2 / spread.median * 100 else 0
            table.insert(texts, `{formatMicros(spread.median)} ±{string.format("%.0f", share)}%`)
            local apart = summarize(cell.taskMedians)
            if #cell.taskMedians > 1 and apart.low > 0 then
                local ratio = apart.high / apart.low
                table.insert(ratios, ratio)
                if ratio > widest then
                    widest, widestAt = ratio, `{row}, {option}`
                end
            end
        end
        if timed then
            table.insert(lines, `| {row} | {table.concat(texts, " | ")} |`)
        end
    end
    if #ratios > 0 then
        table.insert(lines, "")
        table.insert(
            lines,
            `Between the servers: the slower task's median over the faster one's is `
                .. `{string.format("%.2f", summarize(ratios).median)} for the median cell, `
                .. `{string.format("%.2f", widest)} at most ({widestAt}).`
        )
    end
    return lines
end

return formatTimeTable
