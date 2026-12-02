-- The audit event of one applied operation (design 11.5). Pure: the event shares no table with
-- what it was built from, so it can wait in a buffer while the game goes on. The record, the
-- session, the other record and the amounts after come from the core, with the operation.
local AuditTypes = require("./AuditTypes")
local Kura = require("./roblox_packages/Kura")
local copyLists = Kura.plugin.copyLists

local function buildEvent(applied: AuditTypes.Applied, context: AuditTypes.EventContext): AuditTypes.OperationEvent
    return {
        operation = applied.operation,
        category = applied.category,
        id = applied.id,
        record = applied.record,
        deltas = table.clone(applied.deltas),
        balances = table.clone(applied.balances),
        uniquesIn = copyLists(applied.uniquesIn),
        uniquesOut = copyLists(applied.uniquesOut),
        counterpart = applied.counterpart,
        once = applied.once,
        session = applied.session,
        build = context.build,
        server = context.server,
        at = context.at,
    }
end

return buildEvent
