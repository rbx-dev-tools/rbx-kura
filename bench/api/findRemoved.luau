-- The names an API snapshot takes away from an older one (`buildApi`): a type, a member or a value
-- of the old lines that no new line names. A rename is one of them, since the old name is gone. A
-- changed type keeps its name and is not listed: the diff of the snapshot shows it to the review.
-- Pure.
local ApiFormat = require("./ApiFormat")

local function namesOf(text: string): { [string]: boolean }
    local names: { [string]: boolean } = {}
    for _, line in string.split(text, "\n") do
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
