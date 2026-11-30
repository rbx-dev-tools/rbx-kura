-- The entry a slice stores for a text a player wrote (requirement E11, E7): the raw text and its
-- author, checked for valid UTF-8 and for length. The text is never filtered here: it is filtered
-- each time it is shown.
local PlayerDataTypes = require("../../PlayerDataTypes")
local PlayerTextTypes = require("./PlayerTextTypes")

local function refuse(
    reason: PlayerTextTypes.EntryRefusal,
    detail: string
): PlayerDataTypes.Result<PlayerTextTypes.Entry>
    local why: string = reason
    return { ok = false, reason = why, detail = detail }
end

local function makeEntry(
    state: PlayerTextTypes.State,
    text: string,
    author: number
): PlayerDataTypes.Result<PlayerTextTypes.Entry>
    if type(text) ~= "string" then
        return refuse("Invalid", "the text is not a string")
    end
    local length = utf8.len(text)
    if length == nil then
        return refuse("Invalid", "the text is not valid UTF-8")
    elseif length > state.maxLength then
        return refuse("TooLarge", `the text has {length} characters, over {state.maxLength}`)
    elseif type(author) ~= "number" or author % 1 ~= 0 or author < 1 then
        return refuse("Invalid", "the author is not a user id")
    end
    return { ok = true, value = { text = text, author = author } }
end

return makeEntry
