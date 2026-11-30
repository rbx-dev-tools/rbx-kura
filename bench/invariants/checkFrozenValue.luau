-- P2, the freeze of value: a server whose save failed, or whose save has an unknown outcome, no
-- longer lets value leave the record until a save succeeds (scenario `failedSaveThenTransfer`).
--
-- For each session, the last result its library reported for a save tells whether value is
-- frozen: anything but `Saved` freezes it. Every gift, trade, drop or deposit the game let through
-- meanwhile is a breach. A transaction that ended abandoned moved nothing and is not counted.
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")

local checkFrozenValue: InvariantTypes.Check = function(facts, report)
    -- The last save result of each live session, by "server/user".
    local last: { [string]: string } = {}
    for _, event in facts.events do
        local user, server = event.user, event.server
        if user and server then
            local visit = `{server}/{user}`
            if event.kind == "loaded" or event.kind == "sessionEnd" then
                last[visit] = nil
            elseif event.kind == "save" and event.result then
                last[visit] = event.result
            elseif
                InvariantFormat.OUTFLOWS[event.kind]
                and last[visit] ~= nil
                and last[visit] ~= "Saved"
                and not (event.id and facts.abandoned[event.id])
            then
                table.insert(report.violations, {
                    id = "P2",
                    rule = "value left a record whose last save had not succeeded",
                    t = event.t,
                    server = server,
                    user = user,
                    detail = `{event.kind} {event.id or ""} after a save reported {last[visit]}`,
                })
            end
        end
    end
end

return checkFrozenValue
