-- Finishes, after the load of a world record, the members a creation left "creating" (N8). Runs
-- in a task of its own. The member record's key is read once: present, the member becomes
-- "ready"; absent and older than `MEMBER_STALE_SECONDS`, the member leaves, since no creation
-- writes its key that late (`addRecord` gives up past `CREATE_DEADLINE_SECONDS`, and its load
-- within `LOAD_TIMEOUT_SECONDS`); absent and younger, it stays, as a creation may still be on its
-- way. A member this server is creating right now is left alone. Yields.
local RecordsFormat = require("./RecordsFormat")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local announceRepair = require("./announceRepair")
local heldSession = require("./heldSession")
local idOf = require("../naming/idOf")
local nameRecord = require("../naming/nameRecord")
local readFresh = require("../session/readFresh")
local readMembers = require("./readMembers")
local writeMember = require("./writeMember")

local function completeMembers(context: SessionTypes.Context, world: SessionTypes.Session, members: unknown)
    local busy = context.recordsBusy
    local worldId = world.id
    if busy == nil or type(worldId) ~= "string" then
        return
    end
    for text, entry in readMembers(members) do
        local userId = tonumber(text)
        if entry.state ~= "creating" or userId == nil then
            continue
        end
        local id = idOf({ kind = "member", userId = userId, world = worldId })
        if busy[id] then
            continue
        end
        local name = nameRecord(context.naming, id, context.services.server.isStudio)
        local fresh = readFresh(context, name, SessionFormat.CALL_TIMEOUT_SECONDS)
        local now = readMembers(world.zones[RecordsFormat.MEMBERS_ZONE])[text]
        if
            fresh == nil
            or busy[id]
            or heldSession(context, worldId) ~= world
            or now == nil
            or now.state ~= "creating"
        then
            continue
        elseif fresh.value ~= nil then
            writeMember(world, userId, { state = "ready", since = now.since })
            announceRepair(context, world, id, "Ready")
        elseif context.services.clocks.time() - now.since > RecordsFormat.MEMBER_STALE_SECONDS then
            writeMember(world, userId, nil)
            announceRepair(context, world, id, "Dropped")
        end
    end
end

return completeMembers
