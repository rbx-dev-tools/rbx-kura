-- The script a Luau execution task is sent: the options of the run as a first line, then the
-- source of `bench/cloud/task/main.luau`, which reads them as `OPTIONS`.
local RealTypes = require("../conformance/real/RealTypes")

local function taskScript(source: string, options: RealTypes.Options): string
    local header = string.format(
        "local OPTIONS = { runId = %q, hourWindowSeconds = %d }",
        options.runId,
        options.hourWindowSeconds
    )
    return `{header}\n{source}`
end

return taskScript
