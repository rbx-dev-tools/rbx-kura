-- Reads the records of the study out of what a task printed and returned: the lines that hold the
-- record prefix, each followed by JSON. Other lines are the server's own and are ignored; a record
-- that comes twice (printed, then returned) counts once. Gives the decoded records, in order.
local ImmutFormat = require("../ImmutFormat")

local function parseStudyLines(lines: { string }, decode: (json: string) -> unknown): { unknown }
    local records: { unknown } = {}
    local seen: { [string]: boolean } = {}
    local prefix = ImmutFormat.RECORD_PREFIX
    for _, line in lines do
        local at = string.find(line, prefix, 1, true)
        if at == nil then
            continue
        end
        local json = string.sub(line, at + #prefix)
        if seen[json] then
            continue
        end
        seen[json] = true
        local ok, decoded = pcall(decode, json)
        table.insert(records, if ok then decoded else false)
    end
    return records
end

return parseStudyLines
