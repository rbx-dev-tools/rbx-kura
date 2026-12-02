-- The visit of the zone `meta.fresh` of a record (design 35.4): the session id of the load that
-- cleared the player's profile when they joined under `freshOnJoin`. Nil when the zone is absent
-- or is not one this build can read, so a record from before it never raises here.
local RecordFormat = require("./RecordFormat")
local asTable = require("../../libraries/asTable")

local function readVisit(zones: { [string]: unknown }): string?
    local fields = asTable(zones[RecordFormat.FRESH_ZONE])
    local visit = if fields ~= nil then fields.visit else nil
    return if type(visit) == "string" then visit else nil
end

return readVisit
