-- The members of a world record (N8) narrowed from the zone as stored: an absent zone has no
-- member, and an entry this build cannot read is left out.
local RecordsTypes = require("./RecordsTypes")
local asTable = require("../../libraries/asTable")

local function readMembers(zone: unknown): RecordsTypes.Members
    local members: RecordsTypes.Members = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for key, value in stored do
        local fields = asTable(value)
        local state = if fields ~= nil then fields.state else nil
        local since = if fields ~= nil then fields.since else nil
        if type(key) == "string" and type(since) == "number" then
            if state == "creating" then
                members[key] = { state = "creating", since = since }
            elseif state == "ready" then
                members[key] = { state = "ready", since = since }
            end
        end
    end
    return members
end

return readMembers
