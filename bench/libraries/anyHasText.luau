-- Whether one of the texts holds `part` as plain text (`hasText`): what the specs check the lines
-- of a report, or the failures and warnings a world recorded, with.
local hasText = require("./hasText")

local function anyHasText(texts: { string }, part: string): boolean
    for _, text in texts do
        if hasText(text, part) then
            return true
        end
    end
    return false
end

return anyHasText
