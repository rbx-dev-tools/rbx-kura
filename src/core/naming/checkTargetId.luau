-- Whether `id` can name the record a public call is told to give value to or write into
-- (another player, or a record of the world): nil, or what is wrong in words. A game often hands
-- such an id straight from a client, so a bad one is answered, never raised. A player id is a
-- positive whole number of at most twelve digits (`LONGEST_USER_ID`); the negative ids of a
-- local Studio playtest pass in Studio only, as in key names (`judgedUserId`). A string made of digits is refused: it is a
-- user id that was not converted, and as a world id it would take value to a record nobody
-- plays. Whether an account exists cannot be known without yielding, so it is not asked.
local NamingFormat = require("./NamingFormat")
local judgedUserId = require("./judgedUserId")
local subjectOf = require("./subjectOf")

local function checkTargetId(id: unknown, isStudio: boolean): string?
    if type(id) == "number" then
        local size = judgedUserId(id, isStudio)
        if id % 1 == 0 and size >= 1 and size <= NamingFormat.LONGEST_USER_ID then
            return nil
        end
        return `a user id is a positive whole number of at most 12 digits, got {id}`
    elseif type(id) ~= "string" then
        return `a user id or the id of a record is expected, got a {type(id)}`
    elseif string.match(id, "^%s*[%+%-]?%d*%.?%d+%s*$") ~= nil then
        return `a user id is a number, not the string "{id}"`
    elseif #id >= NamingFormat.MAX_KEY_LENGTH or subjectOf(id) == nil then
        return "the string is not the id of a record"
    end
    return nil
end

return checkTargetId
