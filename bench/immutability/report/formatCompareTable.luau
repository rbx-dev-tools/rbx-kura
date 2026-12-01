-- What compares values after an operation (totals with and without their per-item cache, an
-- identity diff), one column per source, in microseconds (median of the pooled rounds). The cost
-- of the cache alone is the cached row minus the wear alone.
local ImmutTypes = require("../ImmutTypes")
local collectCells = require("./collectCells")
local formatMicros = require("./formatMicros")
local summarize = require("../measure/summarize")

local function formatCompareTable(sources: { ImmutTypes.Source }): { string }
    local labels: { string } = {}
    local columns: { { [string]: number } } = {}
    local rows: { string } = {}
    local known: { [string]: boolean } = {}
    for _, source in sources do
        table.insert(labels, source.label)
        local medians: { [string]: number } = {}
        local order, cells = collectCells(source)
        for _, row in order do
            local cell = cells[row]["-"]
            if cell ~= nil then
                medians[row] = summarize(cell.rounds).median
                if not known[row] then
                    known[row] = true
                    table.insert(rows, row)
                end
            end
        end
        table.insert(columns, medians)
    end
    local lines = {
        `| comparison | {table.concat(labels, " | ")} |`,
        "|---|" .. string.rep("---|", #labels),
    }
    for _, row in rows do
        local texts: { string } = {}
        for _, medians in columns do
            local value = medians[row]
            table.insert(texts, if value ~= nil then formatMicros(value) else "-")
        end
        table.insert(lines, `| {row} | {table.concat(texts, " | ")} |`)
    end
    return lines
end

return formatCompareTable
