-- The first slice of the record this build does not declare, or nil (requirement A21, design 29.6).
-- Pure; it runs in `prepareLoad` after the steps, on the copy, and only when `unknownSlices` is
-- "refuse": the keys of `record.data` no declared slice holds. The fields of a slice are not
-- searched: a game that wants a closed shape gives the slice a strict `validate` (the recipe "A
-- strict shape for a slice").
--
-- The zones of the modules are not in `record.data`. A retired slice, which a move reads, is
-- declared: not unknown. The search is in the order of the sorted keys, so the same record
-- answers the same.
local NamingTypes = require("../naming/NamingTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local holdsSlice = require("./holdsSlice")
local listsOf = require("./listsOf")

local function sortedKeys(data: { [string]: unknown }): { string }
    local names: { string } = {}
    for name in data do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

local function findUnknownKeys(
    record: RecordTypes.Record,
    registry: SliceTypes.Registry,
    kind: NamingTypes.RecordKind?
): SliceTypes.UnknownKey?
    if registry.unknownSlices ~= "refuse" then
        return nil
    end
    for _, key in sortedKeys(record.data) do
        local lists = listsOf(registry, key)
        if lists == nil or (kind ~= nil and not holdsSlice(lists.kind, kind)) then
            return { slice = key }
        end
    end
    return nil
end

return findUnknownKeys
