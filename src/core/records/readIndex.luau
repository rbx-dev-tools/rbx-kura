-- The index of a profile (N8) narrowed from the zone as stored: an absent zone is an empty index,
-- and an entry this build cannot read is left out (a newer build may write more states).
local RecordsTypes = require("./RecordsTypes")
local asTable = require("../../libraries/asTable")

local function stateOf(value: unknown): RecordsTypes.IndexState?
    if value == "creating" then
        return "creating"
    elseif value == "ready" then
        return "ready"
    elseif value == "deleting" then
        return "deleting"
    end
    return nil
end

local function readIndex(zone: unknown): RecordsTypes.Index
    local index: RecordsTypes.Index = {}
    local stored: { [unknown]: unknown } = asTable(zone) or {}
    for key, value in stored do
        local fields = asTable(value)
        local state: RecordsTypes.IndexState? = if fields ~= nil then stateOf(fields.state) else nil
        local order = if fields ~= nil then fields.order else nil
        if type(key) == "string" and state ~= nil and type(order) == "number" then
            local entry: RecordsTypes.IndexEntry = { state = state, order = order }
            index[key] = entry
        end
    end
    return index
end

return readIndex
