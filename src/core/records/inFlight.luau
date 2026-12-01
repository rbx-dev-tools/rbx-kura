-- Whether the zones of a record hold value on its way (N8): an entry in one of the zones of
-- `RecordsFormat.IN_FLIGHT_ZONES`. Pure: it reads the zones of a session or of a stored record.
local RecordsFormat = require("./RecordsFormat")
local asTable = require("../../libraries/asTable")

local function inFlight(zones: { [string]: unknown }): boolean
    for _, name in RecordsFormat.IN_FLIGHT_ZONES do
        local zone = zones[name]
        local entries = asTable(zone)
        if (entries ~= nil and next(entries) ~= nil) or (zone ~= nil and entries == nil) then
            return true
        end
    end
    return false
end

return inFlight
