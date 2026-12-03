-- T4: a record that belongs to no player, held in turn by servers with no player on them, keeps
-- what was confirmed and is held by one server at a time. Judged from the events the scenario
-- `worldRecord` records:
--
--   worldLoad   a load ended (`result` "ok" or the library's reason, `amount` the counter loaded)
--   worldTick   an operation was accepted (`amount` the counter it left)
--   worldSaved  a save was confirmed (`amount` the counter it carried)
--   worldEnded  the session ended (`result` "released" when its release was confirmed, or "lost")
--   worldClose  a holder's server shut down (`amount` the seconds, `result` "finished" or "late")
--
-- The rules:
--
--   saveKept      a load gives at least every counter a save confirmed before it (E3)
--   handover      a load that follows a confirmed release gives the very counter its holder last
--                 had: an operation accepted after the release took its value would be lost
--   noInvention   a load gives no more than any holder reached
--   oneHolder     no operation is accepted on a server once another server loaded the world (P1)
--   closedInTime  a shutdown finished within the close budget, the release with it (E4)
--   readBack      the last load of the story succeeded
local InvariantTypes = require("./InvariantTypes")

local checkWorlds: InvariantTypes.Check = function(facts, report)
    local function breach(id: string, rule: string, t: number, server: string?, detail: string)
        table.insert(report.violations, { id = id, rule = rule, t = t, server = server, detail = detail })
    end
    local seen = false
    local holder: string? = nil
    local last: { [string]: number } = {}
    local saved, reached = 0, 0
    local released: number? = nil
    local lastLoad: { t: number, result: string? }? = nil
    for _, event in facts.events do
        local kind, server, amount = event.kind, event.server, event.amount
        if string.sub(kind, 1, 5) ~= "world" or server == nil then
            continue
        end
        seen = true
        if kind == "worldLoad" then
            lastLoad = { t = event.t, result = event.result }
            if event.result == "ok" and amount ~= nil then
                if amount < saved then
                    breach("E3", "saveKept", event.t, server, `loaded {amount}, but a save confirmed {saved}`)
                end
                if amount > reached then
                    breach("T4", "noInvention", event.t, server, `loaded {amount}, no holder reached past {reached}`)
                end
                if released ~= nil and amount ~= released then
                    breach("T4", "handover", event.t, server, `loaded {amount} after a release of {released}`)
                end
                released = nil
                holder = server
                last[server] = amount
            end
        elseif kind == "worldTick" and amount ~= nil then
            if holder ~= server then
                breach("P1", "oneHolder", event.t, server, `an operation accepted while {holder or "no server"} holds`)
            end
            last[server] = amount
            reached = math.max(reached, amount)
        elseif kind == "worldSaved" and amount ~= nil then
            saved = math.max(saved, amount)
        elseif kind == "worldEnded" then
            if holder == server then
                holder = nil
                released = if event.result == "released" then last[server] else nil
            end
        elseif kind == "worldClose" and event.result ~= "finished" then
            breach("E4", "closedInTime", event.t, server, `the shutdown took {amount or 0} s, past the budget`)
        end
    end
    if seen and (lastLoad == nil or lastLoad.result ~= "ok") then
        local t = if lastLoad ~= nil then lastLoad.t else facts.restAt
        breach("T4", "readBack", t, nil, `the last load answered {if lastLoad then lastLoad.result else "nothing"}`)
    end
end

return checkWorlds
