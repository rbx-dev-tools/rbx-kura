-- Whether `text` holds `part` as plain text, with no pattern character read as one: what the specs
-- check a printed report or an error message with.
local function hasText(text: string, part: string): boolean
    return string.find(text, part, 1, true) ~= nil
end

return hasText
