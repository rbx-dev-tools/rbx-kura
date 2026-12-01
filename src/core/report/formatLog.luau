-- The one-line message of a log event, built from its fields (requirement X7):
--
--   [playerdata] debug save player/u1234567890 session=a#1 epoch=3 outcome=Saved call=0.120s
--
-- The fields keep a fixed order, so lines of one step line up in a log; durations are sorted by
-- name.
local ServiceTypes = require("../services/ServiceTypes")

local function formatLog(event: ServiceTypes.LogEvent): string
    local parts = { "[playerdata]", event.level, event.step }
    if event.record ~= nil then
        table.insert(parts, event.record)
    end
    local function field(name: string, value: unknown)
        if value ~= nil then
            table.insert(parts, `{name}={tostring(value)}`)
        end
    end
    field("user", event.user)
    field("session", event.session)
    field("epoch", event.epoch)
    field("operation", event.operation)
    field("counterpart", event.counterpart)
    field("transaction", event.transaction)
    field("outcome", event.outcome)
    local durations = event.durations
    if durations ~= nil then
        local names: { string } = {}
        for name in durations do
            table.insert(names, name)
        end
        table.sort(names)
        for _, name in names do
            table.insert(parts, string.format("%s=%.3fs", name, durations[name]))
        end
    end
    return table.concat(parts, " ")
end

return formatLog
