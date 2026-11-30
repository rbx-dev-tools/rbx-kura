-- A worker that breaks, or that answers at once, for `sweepInParallel.spec.luau`:
-- `lune run bench/sweep/brokenWorker -- <how> [<lune>]`.
--
-- - `dies` reads its first seed, writes to its error output and exits with code 5.
-- - `silent` reads it and never answers, until it ends by itself after 20 seconds.
-- - `shim` stands for a launcher in front of Lune: it runs `<lune>` on `silent` with its own
--   input and outputs, so killing it leaves that Lune running with the output open.
-- - `garbled` answers a line that is not an outcome.
-- - `stranger` answers an outcome for the next seed instead.
-- - `answers` answers every seed at once with an outcome of no violation.
local SweepFormat = require("./SweepFormat")
local emptyMetrics = require("../invariants/emptyMetrics")
local encodeOutcome = require("./encodeOutcome")
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local arguments = if process.args[1] == "--" then { table.unpack(process.args, 2) } else process.args
local how = arguments[1]

-- An outcome of no violation for one request line, or nil when the line is not one.
local function answerFor(line: string, shift: number): string?
    local scenario, seed = string.match(line, "^(%S+) (%d+)")
    if scenario == nil or tonumber(seed) == nil then
        return nil
    end
    return SweepFormat.OUTCOME_PREFIX
        .. encodeOutcome({
            scenario = scenario,
            seed = (tonumber(seed) or 0) + shift,
            violations = {},
            metrics = emptyMetrics(),
            seconds = 1,
            steps = 1,
            hostSeconds = 0,
        })
end

if how == "shim" then
    process.exec(arguments[2] or "lune", { "run", "bench/sweep/brokenWorker", "--", "silent" }, { stdio = "inherit" })
    process.exit(0)
elseif how == "answers" then
    while true do
        local line = stdio.readLine()
        local answer = if line then answerFor(line, 0) else nil
        if answer ~= nil then
            stdio.write(answer .. "\n")
        else
            process.exit(0)
        end
    end
end

local first = stdio.readLine()
if how == "dies" then
    stdio.ewrite("broken on purpose\n")
    process.exit(5)
elseif how == "garbled" then
    stdio.write("@outcome {not json\n")
elseif how == "stranger" then
    stdio.write((answerFor(first or "", 1) or "") .. "\n")
end
task.wait(20)
process.exit(0)
