-- A34: under `freshOnJoin`, a player who joins starts from the defaults of every slice. The first
-- load after each join of `facts.freshJoins` (every join on a server whose build has the option,
-- but a teleport arrival) must show no earn. What a teleport keeps is judged by the loss measure,
-- as for any change of server: a fresh join resets that measure, and nothing else does.
local InvariantTypes = require("./InvariantTypes")

local checkFreshJoins: InvariantTypes.Check = function(facts, report)
    -- The joins whose load is still to come, by "server/user".
    local waiting: { [string]: boolean } = {}
    for _, event in facts.events do
        local server, user = event.server, event.user
        if server == nil or user == nil then
            continue
        end
        local visit = `{server}/{user}`
        if event.kind == "join" then
            if facts.freshJoins[event.seq] then
                waiting[visit] = true
            else
                waiting[visit] = nil
            end
        elseif event.kind == "loaded" and waiting[visit] then
            waiting[visit] = nil
            if (event.amount or 0) > 0 then
                table.insert(report.violations, {
                    id = "A34",
                    rule = "a player who joined under freshOnJoin was given their earlier data",
                    t = event.t,
                    server = server,
                    user = user,
                    detail = `{event.amount} earns loaded`,
                })
            end
        end
    end
end

return checkFreshJoins
