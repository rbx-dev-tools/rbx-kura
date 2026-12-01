-- What an id names (N7), the inverse of `idOf`: a number is a profile, a string with no
-- separator a world, and "slot/u<userId>.s<slot>" or "member/u<userId>.w<world>" a slot or a
-- member record. Nil for an id that names nothing, a name between records of a profile or a
-- world among them: the API takes those by their user id and world id.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")

local function subjectOf(id: number | string): NamingTypes.Subject?
    if type(id) == "number" then
        return if id % 1 == 0 then { kind = "player", userId = id } else nil
    end
    local cut = string.find(id, NamingFormat.RECORD_SEPARATOR, 1, true)
    if cut == nil then
        return if string.match(id, NamingFormat.PART_PATTERN) ~= nil then { kind = "world", id = id } else nil
    end
    local kind, rest = string.sub(id, 1, cut - 1), string.sub(id, cut + 1)
    local digits, prefix, part = string.match(rest, "^" .. NamingFormat.PLAYER_PREFIX .. "(%-?%d+)%.(%a)(.*)$")
    if digits == nil or prefix == nil or part == nil or string.match(part, NamingFormat.PART_PATTERN) == nil then
        return nil
    end
    local userId = tonumber(digits)
    -- The digits as `idOf` writes them, and nothing else: no padding, no "-0".
    if userId == nil or string.format("%d", userId) ~= digits then
        return nil
    end
    if kind == NamingFormat.SLOT_KIND and prefix == NamingFormat.SLOT_PREFIX then
        return { kind = "slot", userId = userId, slot = part }
    elseif kind == NamingFormat.MEMBER_KIND and prefix == NamingFormat.WORLD_PREFIX then
        return { kind = "member", userId = userId, world = part }
    end
    return nil
end

return subjectOf
