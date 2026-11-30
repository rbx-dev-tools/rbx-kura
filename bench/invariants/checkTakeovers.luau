-- P3: a taker never takes over from a live holder. The run recorded, at the instant of the write,
-- every record whose lock passed to another server while its holder was running and still let
-- value leave that profile (`bench/scenarios/watchTakeovers.luau`). Each one is a breach: the
-- holder had a live lease, whatever the taker believed.
local InvariantTypes = require("./InvariantTypes")

local checkTakeovers: InvariantTypes.Check = function(facts, report)
    for _, event in facts.events do
        if event.kind == "takenFromLive" then
            table.insert(report.violations, {
                id = "P3",
                rule = "a record was taken from a holder that still served it",
                t = event.t,
                server = event.server,
                user = event.user,
                detail = `taken by a write of {event.detail or "?"}`,
            })
        end
    end
end

return checkTakeovers
