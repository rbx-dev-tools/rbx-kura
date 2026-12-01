-- The id the API takes for a record (N7): the user id for a profile, the world id for a world,
-- and for a slot or a member record the name it goes by between records,
-- "slot/u<userId>.s<slot>" and "member/u<userId>.w<world>". A string holding the separator is
-- never a world id (`PART_PATTERN` forbids it), so no id of version 7 changes meaning.
-- `subjectOf` is its inverse. Raises on a part a name cannot hold.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function checkPart(what: string, part: string)
    if string.match(part, NamingFormat.PART_PATTERN) == nil then
        error(`the {what} "{part}" may only hold letters, digits, underscores and dashes`, 0)
    end
end

-- "<kind>/u<userId>.<prefix><part>"
local function ownId(kind: string, userId: number, prefix: string, part: string): string
    if userId % 1 ~= 0 then
        error(`a user id is a whole number, got {userId}`, 0)
    end
    return kind
        .. NamingFormat.RECORD_SEPARATOR
        .. NamingFormat.PLAYER_PREFIX
        .. string.format("%d", userId)
        .. NamingFormat.SEPARATOR
        .. prefix
        .. part
end

local function idOf(subject: NamingTypes.Subject): number | string
    if subject.kind == "player" then
        if subject.userId % 1 ~= 0 then
            error(`a user id is a whole number, got {subject.userId}`, 0)
        end
        return subject.userId
    elseif subject.kind == "world" then
        checkPart("world id", subject.id)
        return subject.id
    elseif subject.kind == "slot" then
        checkPart("slot", subject.slot)
        return ownId(NamingFormat.SLOT_KIND, subject.userId, NamingFormat.SLOT_PREFIX, subject.slot)
    elseif subject.kind == "member" then
        checkPart("world id", subject.world)
        return ownId(NamingFormat.MEMBER_KIND, subject.userId, NamingFormat.WORLD_PREFIX, subject.world)
    else
        return exhaustiveMatch(subject.kind)
    end
end

return idOf
