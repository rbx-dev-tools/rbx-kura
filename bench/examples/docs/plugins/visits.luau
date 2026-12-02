-- Writing a plug-in, level 3: a module with a zone of its own in the record, through the plug-in
-- interface of `store.host`. It counts the sessions of each record.
local Kura = require("../../../../src")

--- page
type Visits = {
    -- The sessions of a record this server holds, this one included; 0 when it holds none.
    count: (id: Kura.Id) -> number,
}

local function asCount(value: unknown): number
    return if type(value) == "number" then value else 0
end

-- Before any record is loaded.
local function createVisits(store: Kura.Store): Visits
    local host = store.host
    host.register({
        name = "visits",
        zones = { "visits" },
        -- What the zone becomes in this write: the count in memory, never lower than the stored
        -- one. Pure and never yields: the data store may run it again.
        merge = function(_zone, stored, memory, _save)
            return math.max(asCount(stored), asCount(memory))
        end,
    })

    -- Each session loaded on this server counts once.
    store.observe(function(id)
        local session = host.sessionOf(host.recordOf(id))
        if session ~= nil then
            host.setZone(session, "visits", asCount(host.zone(session, "visits")) + 1)
        end
        return nil
    end)

    return {
        count = function(id)
            local session = host.sessionOf(host.recordOf(id))
            return if session == nil then 0 else asCount(host.zone(session, "visits"))
        end,
    }
end
--- end

return createVisits
