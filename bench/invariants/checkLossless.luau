-- P4: a player who changes server finds everything. In a scenario that injects nothing that may
-- cost progress (a change of server, a quick return, a game update), any progress the player had
-- seen and that the next load or the final state lacks is a breach. It runs after
-- `measureDataLost`, whose measure it reads.
local InvariantTypes = require("./InvariantTypes")

local checkLossless: InvariantTypes.Check = function(facts, report)
    local metrics = report.metrics
    if facts.lossless and metrics.dataLostActions > 0 then
        table.insert(report.violations, {
            id = "P4",
            rule = "a player who changed server did not find everything",
            t = facts.restAt,
            detail = `{metrics.dataLostActions} actions lost, {string.format("%.1f", metrics.dataLostSeconds)} s of play`,
        })
    end
end

return checkLossless
