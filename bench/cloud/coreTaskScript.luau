-- The script one task of the core suite is sent: the options of the run and the role of this
-- task as a first line, then the source of `bench/cloud/task/realcore.luau`, which reads them as
-- `OPTIONS`.
local CoreRunTypes = require("../realcore/CoreRunTypes")

local function coreTaskScript(source: string, options: CoreRunTypes.Options): string
    local header = string.format("local OPTIONS = { runId = %q, role = %q }", options.runId, options.role)
    return `{header}\n{source}`
end

return coreTaskScript
