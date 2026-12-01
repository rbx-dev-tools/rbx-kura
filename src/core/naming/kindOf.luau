-- The kind of record an id names (N7), or nil for an id that names none (`subjectOf`).
local NamingTypes = require("./NamingTypes")
local subjectOf = require("./subjectOf")

local function kindOf(id: number | string): NamingTypes.RecordKind?
    local subject = subjectOf(id)
    return if subject ~= nil then subject.kind else nil
end

return kindOf
