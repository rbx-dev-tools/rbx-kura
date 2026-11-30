-- Replaces the zone `ground` of a session by a copy with one entry set, or removed when `entry`
-- is nil. A zone is never changed in place: the snapshot of a save may hold the previous one.
local DropFormat = require("./DropFormat")
local DropTypes = require("./DropTypes")
local InboxTypes = require("../inbox/InboxTypes")
local asTable = require("../../libraries/asTable")

local function setGrounded(host: InboxTypes.Host, session: InboxTypes.Session, item: string, entry: DropTypes.Grounded?)
    local ground: { [unknown]: unknown } = table.clone(asTable(host.zone(session, DropFormat.ZONE_GROUND)) or {})
    ground[item] = entry
    host.setZone(session, DropFormat.ZONE_GROUND, ground)
end

return setGrounded
