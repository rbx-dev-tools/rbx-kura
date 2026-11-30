-- The audit event of one applied operation (design 11.5). Pure: the event shares no table with
-- what it was built from, so it can wait in a buffer while the game goes on.
local AuditTypes = require("./AuditTypes")

local function buildEvent(applied: AuditTypes.Applied, context: AuditTypes.EventContext): AuditTypes.OperationEvent
    local balances = context.balances
    return {
        operation = applied.operation,
        category = applied.category,
        id = applied.id,
        record = context.record,
        deltas = table.clone(applied.deltas),
        balances = if balances ~= nil then table.clone(balances) else nil,
        uniquesIn = table.clone(applied.uniquesIn),
        uniquesOut = table.clone(applied.uniquesOut),
        counterpart = context.counterpart,
        once = applied.once,
        session = context.session,
        build = context.build,
        server = context.server,
        at = context.at,
    }
end

return buildEvent
