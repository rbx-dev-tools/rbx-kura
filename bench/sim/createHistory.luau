-- The recorded history of a run: every commit, session change, game action and injected failure,
-- numbered and dated with the true time. The invariants are checked on it after the run.
local SimTypes = require("./SimTypes")

local function createHistory(scheduler: SimTypes.Scheduler): SimTypes.History
    local events: { SimTypes.Event } = {}

    return {
        events = events,
        record = function(fields: SimTypes.EventFields)
            table.insert(events, {
                seq = #events + 1,
                t = scheduler.now(),
                kind = fields.kind,
                server = fields.server,
                user = fields.user,
                other = fields.other,
                store = fields.store,
                key = fields.key,
                id = fields.id,
                amount = fields.amount,
                result = fields.result,
                detail = fields.detail,
                ghost = fields.ghost,
                value = fields.value,
                calledAt = fields.calledAt,
            })
        end,
    }
end

return createHistory
