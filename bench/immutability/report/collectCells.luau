-- The measures of one source, by row then option, with the rounds of every task pooled, and the
-- rows in the order they were first measured.
local ImmutTypes = require("../ImmutTypes")
local summarize = require("../measure/summarize")

local function collectCells(source: ImmutTypes.Source): ({ string }, { [string]: { [string]: ImmutTypes.Cell } })
    local rows: { string } = {}
    local cells: { [string]: { [string]: ImmutTypes.Cell } } = {}
    for _, record in source.results.times do
        if record.variant ~= source.variant then
            continue
        end
        local row = cells[record.row]
        if row == nil then
            row = {}
            cells[record.row] = row
            table.insert(rows, record.row)
        end
        local cell = row[record.option]
        if cell == nil then
            cell = { rounds = {}, heap = {}, taskMedians = {} }
            row[record.option] = cell
        end
        table.move(record.rounds, 1, #record.rounds, #cell.rounds + 1, cell.rounds)
        table.move(record.heap, 1, #record.heap, #cell.heap + 1, cell.heap)
        table.insert(cell.taskMedians, summarize(record.rounds).median)
    end
    return rows, cells
end

return collectCells
