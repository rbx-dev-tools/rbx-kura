-- The names an API snapshot takes away from the stable section of an older one (`renderApi`): a
-- type, a member or a value of its stable lines that the new stable section no longer names. A
-- rename is one of them, since the old name is gone, and so is a name moved to the internal section.
-- The internal section may lose anything (requirement A35). A text with no section is all stable. A
-- changed type keeps its name and is not listed: the diff of the snapshot shows it to the review.
-- Pure.
local ApiFormat = require("./ApiFormat")

local function namesOf(text: string): { [string]: boolean }
    local names: { [string]: boolean } = {}
    for _, line in string.split(text, "\n") do
        if line == ApiFormat.INTERNAL_HEADER then
            break
        end
        local at = string.find(line, ApiFormat.SEPARATOR, 1, true)
        if at ~= nil then
            names[string.sub(line, 1, at - 1)] = true
        end
    end
    return names
end

local function findRemoved(old: string, new: string): { string }
    local kept = namesOf(new)
    local removed: { string } = {}
    for name in namesOf(old) do
        if not kept[name] then
            table.insert(removed, name)
        end
    end
    table.sort(removed)
    return removed
end

return findRemoved
