-- Tells the game of one problem it must notice (requirement X8): one line through `report.warn`
-- (the Roblox sink prefixes it with `[kura]`), then `signals.problem` with the store and the key
-- of the record. The line is printed whether a listener is connected or not, so a playtest sees
-- every problem in the server console with no code; `printed` says the line is out already (a
-- failure reported with its stack), and only the signal fires. `id` is nil for a problem of the
-- whole server. Never yields: the signal runs its listeners synchronously.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("../session/SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local nameRecord = require("../naming/nameRecord")

local function reportProblem(
    context: SessionTypes.Context,
    kind: KuraTypes.ProblemKind,
    id: KuraTypes.Id?,
    detail: string,
    transaction: string?,
    printed: boolean?
)
    local services = context.services
    local name = if id ~= nil then nameRecord(context.naming, id, services.server.isStudio) else nil
    local problem: KuraTypes.Problem = {
        kind = kind,
        id = id,
        store = if name ~= nil then name.store else context.naming.storeName,
        key = if name ~= nil then name.key else nil,
        detail = detail,
        transaction = transaction,
        server = services.server.jobId,
        at = services.clocks.time(),
    }
    deepFreeze(problem)
    if not printed then
        local where = if problem.key ~= nil then `{problem.store}/{problem.key}` else problem.store
        local trade = if transaction ~= nil then ` (transaction {transaction})` else ""
        services.report.warn(`{kind} {where}{trade}: {detail}`)
    end
    context.signals.problem.fire(problem)
end

return reportProblem
