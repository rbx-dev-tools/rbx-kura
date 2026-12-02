-- Whether the zones of a record hold value on its way (N8): an entry in one of the zones of
-- `RecordsFormat.IN_FLIGHT_ZONES`, other than the fields that zone keeps for good
-- (`KEPT_FIELDS`). The outcomes a transactions zone keeps once resolved are not on their way:
-- counted as such, a player who ever traded could never be erased nor restored. A zone this build
-- cannot read counts as on its way. Pure: it reads the zones of a session or of a stored record.
local RecordsFormat = require("./RecordsFormat")
local asTable = require("../../libraries/asTable")

local function inFlight(zones: { [string]: unknown }): boolean
    for _, name in RecordsFormat.IN_FLIGHT_ZONES do
        local zone = zones[name]
        local entries = asTable(zone)
        if zone ~= nil and entries == nil then
            return true
        end
        local kept: { [string]: boolean } = RecordsFormat.KEPT_FIELDS[name] or {}
        local fields: { [unknown]: unknown } = entries or {}
        for field in fields do
            if not (type(field) == "string" and kept[field]) then
                return true
            end
        end
    end
    return false
end

return inFlight
