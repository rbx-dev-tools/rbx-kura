-- A worker that breaks, for `sweepInParallel.spec.luau`: `lune run bench/sweep/brokenWorker <how>`.
-- `dies` reads its first seed, writes to its error output and exits with code 5; `silent` reads it
-- and never answers, until it ends by itself after 20 seconds (so a kill that only reaches a
-- launcher in front of Lune leaves nothing running for long); `garbled` answers a line that is not
-- an outcome.
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local how = if process.args[1] == "--" then process.args[2] else process.args[1]
local _ = stdio.readLine()
if how == "dies" then
    stdio.ewrite("broken on purpose\n")
    process.exit(5)
elseif how == "garbled" then
    stdio.write("@outcome {not json\n")
    task.wait(20)
else
    task.wait(20)
end
process.exit(0)
