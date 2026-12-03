-- What an id names: a whole number is a profile, a string of the
-- characters of a name a world. Nil for an id that names nothing, a name between records
-- ("player/u1234567890") among them: the API takes those by their user id and world id.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")

local function subjectOf(id: number | string): NamingTypes.Subject?
    if type(id) == "number" then
        return if id % 1 == 0 then { kind = "player", userId = id } else nil
    end
    return if string.match(id, NamingFormat.PART_PATTERN) ~= nil then { kind = "world", id = id } else nil
end

return subjectOf
