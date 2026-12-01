-- The verdict a server reported for one phase of one run, as the JSON text that follows its line
-- prefix, in a log the runner collected (the sink's file, or a copy of the output). The last
-- report wins. Nil when the log holds none.
local StudioFormat = require("./StudioFormat")

local function findVerdictLine(log: string, runId: string, scenario: string, phase: string): string?
    local prefix = `{StudioFormat.LOG_PREFIX} {runId} {scenario} {phase} `
    local found: string? = nil
    for _, line in string.split(log, "\n") do
        local text = string.gsub(line, "\r$", "")
        if string.sub(text, 1, #prefix) == prefix then
            found = string.sub(text, #prefix + 1)
        end
    end
    return found
end

return findVerdictLine
