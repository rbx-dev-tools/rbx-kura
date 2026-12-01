-- The measures of the writing modes and the development checks (docs/values.md, section 6): what
-- a call of game code costs through `callGame`, what the check of an edit costs on the profiles of
-- docs/values.md, and what an operation on the realistic inventory costs under each configuration
-- of the checks. Run it from the repository root:
--
--   lune run devchecks               the rounds of the published figures
--   lune run devchecks -- --quick    fewer rounds, to check that it runs
--
-- It prints markdown tables. Times are CPU time on the machine that runs it, in Lune.
local ValuesTypes = require("../bench/values/ValuesTypes")
local createPrng = require("../bench/sim/createPrng")
local gameProfile = require("../bench/values/gameProfile")
local measureCallGame = require("../bench/values/measureCallGame")
local measureCheck = require("../bench/values/measureCheck")
local measureDevChecks = require("../bench/values/measureDevChecks")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local quick = table.find(process.args, "--quick") ~= nil

local function format(value: number): string
    return string.format(if value >= 100 then "%.0f" else "%.2f", value)
end

stdio.write("## One call of game code\n\n| Call | µs per call |\n|---|---|\n")
for _, row in measureCallGame() do
    stdio.write(`| {row.name} | {format(row.micros)} |\n`)
end

local profiles: { ValuesTypes.Profile } = {}
for _, items in { 150, 1500 } do
    table.insert(
        profiles,
        { name = `{items} items`, source = "game profile", value = gameProfile(createPrng(7, items), items) }
    )
end
stdio.write(
    "\n## The check of one edit\n\n| Profile | Bytes | Whole value, µs | New tables only, µs |\n|---|---|---|---|\n"
)
for _, row in measureCheck(profiles, if quick then 5 else 100) do
    stdio.write(`| {row.name} | {row.bytes} | {format(row.full)} | {format(row.incremental)} |\n`)
end

stdio.write("\n## One operation on an inventory of 2,000 items\n\n")
stdio.write("| Configuration | `apply`, µs | Save, µs per operation |\n|---|---|---|\n")
for _, row in measureDevChecks(if quick then 2 else 20) do
    stdio.write(`| {row.name} | {format(row.apply)} | {format(row.save)} |\n`)
end
process.exit(0)
