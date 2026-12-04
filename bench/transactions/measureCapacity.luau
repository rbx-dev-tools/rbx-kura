-- How many records one server can hold under the budget of Roblox, by its players: the story of a
-- short shutdown with no injected fault (`createBudgetStory`, `quiet`), over a grid of records and
-- players, a few seeds each. Returns the table as Markdown, one line per pair:
--
--   released     the records the shutdown released, of those held (the others keep their lock,
--                and the next server waits out the lease)
--   value left   records with a move of value since their last save that the shutdown did not
--                write (the move is undone, never half done)
--   refused      moves refused because the lease was not confirmed (`NotConfirmed`), of the moves
--                asked: the renewals did not keep up with the budget
--   next wait    the longest the next server waited for a record
--   violations   any breach of the checks of a transaction run (must be 0)
--
-- `renewSeconds` is the renewal period of the servers, the default when nil; over 30 s the grid
-- goes to more records (`CAPACITY_RECORDS_LONG`).
local TradeFormat = require("./TradeFormat")
local checkTrades = require("./checkTrades")
local createBudgetStory = require("./stories/createBudgetStory")
local runTradeScenario = require("./runTradeScenario")

local function measureCapacity(seeds: number, progress: (line: string) -> (), renewSeconds: number?): string
    local grid: { number } = if renewSeconds ~= nil and renewSeconds > 30
        then TradeFormat.CAPACITY_RECORDS_LONG
        else TradeFormat.CAPACITY_RECORDS
    local period = if renewSeconds ~= nil then `, a renewal period of {renewSeconds} s` else ""
    local lines: { string } = {
        `Seeds 1 to {seeds} of each pair, no injected fault{period}.`,
        "",
        "| Players | Records | Released | Value left | Refused (NotConfirmed) | Next wait, longest | Violations |",
        "|---|---|---|---|---|---|---|",
    }
    for _, players in TradeFormat.CAPACITY_PLAYERS do
        for _, records in grid do
            local held, released, valueLeft, refused, moves, longest, violations = 0, 0, 0, 0, 0, 0, 0
            for seed = 1, seeds do
                local report =
                    checkTrades(runTradeScenario(createBudgetStory(records, players, true, renewSeconds), "ours", seed))
                local counters = report.counters
                held += counters["shutdown.records"] or 0
                released += counters["shutdown.released"] or 0
                valueLeft += counters["shutdown.valueLeft"] or 0
                refused += report.refused.NotConfirmed or 0
                moves += report.trades
                longest = math.max(longest, counters["next.wait.max"] or 0)
                violations += #report.violations
            end
            local line = `| {players} | {records} | {released} of {held} | {valueLeft} | {refused} of {moves} | `
                .. `{string.format("%.0f", longest)} s | {violations} |`
            table.insert(lines, line)
            progress(line)
        end
    end
    return table.concat(lines, "\n") .. "\n"
end

return measureCapacity
