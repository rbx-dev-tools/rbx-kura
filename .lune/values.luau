-- The value measures of docs/values.md: the cost of freezing every value handed out. Run it from
-- the repository root:
--
--   lune run values               every measure, with the rounds of the published figures
--   lune run values -- --quick    fewer rounds, to check that it runs
--
-- It prints markdown tables. Times are CPU time on the machine that runs it, so compare the columns
-- of one run, not runs of two machines.
local ValuesTypes = require("../bench/values/ValuesTypes")
local createPrng = require("../bench/sim/createPrng")
local gameProfile = require("../bench/values/gameProfile")
local measureFreeze = require("../bench/values/measureFreeze")
local measureSessions = require("../bench/values/measureSessions")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local quick = table.find(process.args, "--quick") ~= nil
local rounds = if quick then 5 else 200

local function format(value: number): string
    return string.format(if value >= 100 then "%.0f" else "%.2f", value)
end

local games: { ValuesTypes.Profile } = {}
local sizes: { { name: string, items: number } } =
    { { name = "new player", items = 5 }, { name = "regular", items = 150 }, { name = "veteran", items = 1500 } }
for _, size in sizes do
    table.insert(games, {
        name = size.name,
        source = `game profile, {size.items} items`,
        value = gameProfile(createPrng(7, size.items), size.items),
    })
end

stdio.write("## Freeze, microseconds per call\n\n")
stdio.write(
    "| Profile | Tables | Freeze all (load) | Freeze one edit | Check of that edit | The edit |\n|---|---|---|---|---|---|\n"
)
for _, row in measureFreeze(games, rounds) do
    stdio.write(
        `| {row.name} | {row.tables} | {format(row.load)} | {format(row.update)} | {format(row.check)} | {format(
            row.edit
        )} |\n`
    )
end

stdio.write("\n## Whole sessions, CPU seconds, best of the rounds\n\n")
stdio.write("| Profile | Updates | freezeValues off | on | Cost of the freeze |\n|---|---|---|---|---|\n")
local players, updates, repeats = if quick then 2 else 20, if quick then 20 else 200, if quick then 1 else 5
for _, row in measureSessions(games, players, updates, repeats) do
    stdio.write(
        `| {row.name} | {row.updates} | {string.format("%.3f", row.off)} | {string.format("%.3f", row.on)} | {string.format(
            "%+.1f%%",
            (row.on / row.off - 1) * 100
        )} |\n`
    )
end
