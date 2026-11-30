-- The growth of the heap per operation for one source, in KB: the largest of the pooled rounds.
-- The collector runs inside rounds and frees what they made (a round can even shrink the heap),
-- so every round is a lower bound of what was allocated, and the largest is the closest one. The
-- exact count of tables made and kept is the shape table's.
local ImmutFormat = require("../ImmutFormat")
local ImmutTypes = require("../ImmutTypes")
local collectCells = require("./collectCells")
local formatMicros = require("./formatMicros")
local summarize = require("../measure/summarize")

local function formatHeapTable(source: ImmutTypes.Source): { string }
    local rows, cells = collectCells(source)
    local lines = {
        `| {source.label}: KB per operation | {table.concat(ImmutFormat.TIMED_OPTIONS, " | ")} |`,
        "|---|" .. string.rep("---|", #ImmutFormat.TIMED_OPTIONS),
    }
    for _, row in rows do
        if cells[row]["-"] ~= nil then
            continue
        end
        local texts: { string } = {}
        for _, option in ImmutFormat.TIMED_OPTIONS do
            local cell = cells[row][option]
            table.insert(texts, if cell ~= nil then formatMicros(summarize(cell.heap).high / 1024) else "-")
        end
        table.insert(lines, `| {row} | {table.concat(texts, " | ")} |`)
    end
    return lines
end

return formatHeapTable
