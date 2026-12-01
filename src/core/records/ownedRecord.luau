-- The slot or member record an id names, with its player and its key in the player's store, and
-- whether this instance declares its kind (N7). The reason it cannot be one otherwise: "WrongKind"
-- for an id of a profile, of a world, of a kind the game did not declare, or for no id at all.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local nameRecord = require("../naming/nameRecord")
local subjectOf = require("../naming/subjectOf")

local function ownedRecord(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id
): (RecordsTypes.Owned?, PlayerDataTypes.Reason?)
    local subject = subjectOf(id)
    local kinds = context.kinds
    if subject == nil or kinds == nil then
        return nil, "WrongKind"
    end
    local userId: number
    local world: string? = nil
    if subject.kind == "slot" and kinds.slot ~= nil then
        userId = subject.userId
    elseif subject.kind == "member" and kinds.member ~= nil then
        userId = subject.userId
        world = subject.world
    else
        return nil, "WrongKind"
    end
    local key = nameRecord(context.naming, id, context.services.server.isStudio).key
    return { subject = subject, userId = userId, key = key, world = world }, nil
end

return ownedRecord
