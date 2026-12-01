-- Sets or removes one player of the members of a held world record (N8), replacing the zone as
-- `writeIndexEntry` does. The next save of the world writes it.
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local readMembers = require("./readMembers")

local function writeMember(world: SessionTypes.Session, userId: number, entry: RecordsTypes.MemberEntry?)
    local members = readMembers(world.zones[RecordsFormat.MEMBERS_ZONE])
    local key = string.format("%d", userId)
    if entry ~= nil then
        members[key] = entry
    else
        members[key] = nil
    end
    world.zones[RecordsFormat.MEMBERS_ZONE] = if next(members) ~= nil then members else nil
end

return writeMember
