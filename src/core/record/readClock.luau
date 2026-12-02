-- The zone `meta.clock` of a record (requirement A31, design 32.2), narrowed from what the key
-- holds: nil when the zone is absent or is not one this build can read, so a record written
-- before it, or by a newer build that changed it, never raises here.
local RecordFormat = require("./RecordFormat")
local RecordTypes = require("./RecordTypes")
local asTable = require("../../libraries/asTable")

local function readClock(zones: { [string]: unknown }): RecordTypes.Clock?
    local fields = asTable(zones[RecordFormat.CLOCK_ZONE])
    if fields == nil then
        return nil
    end
    local sessions = fields.sessions
    if type(sessions) ~= "number" or sessions < 0 or sessions ~= math.floor(sessions) then
        return nil
    end
    return { sessions = sessions }
end

return readClock
