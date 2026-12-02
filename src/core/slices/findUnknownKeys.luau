-- The first slice or field a load finds that this build does not declare, or nil (requirement A21,
-- design 29.6). Pure; it runs in `prepareLoad` after the steps, on the copy, and only when an
-- option asks: `unknownSlices = "refuse"` for the keys of `record.data` no declared slice holds,
-- `unknownFields = "refuse"` (the slice's, resolved over the instance's) for the fields of a
-- value its default does not have.
--
-- A field is searched where `findMismatch` treats the default as a record: a table with named
-- fields. A map (an empty default) and an array are skipped, since their keys are the data, and
-- so is a slice whose validator the game wrote, which says nothing of its fields. The zones of
-- the modules are not in `record.data`. A retired slice, which a move reads, is declared: not
-- unknown. The search is in the order of the sorted names, so the same record answers the same.
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")
local holdsSlice = require("./holdsSlice")
local listsOf = require("./listsOf")

local function sortedNames(fields: { [unknown]: unknown }): { string }
    local names: { string } = {}
    for name in fields do
        table.insert(names, tostring(name))
    end
    table.sort(names)
    return names
end

-- The same for the data of a record, whose keys are strings.
local function sortedKeys(data: { [string]: unknown }): { string }
    local names: { string } = {}
    for name in data do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

-- The path of the first field of `value` its template lacks, looking into the fields that are
-- records on both sides.
local function findField(value: unknown, template: unknown, path: string, optional: { [string]: boolean }): string?
    local shape, fields = asTable(template), asTable(value)
    if shape == nil or fields == nil or next(shape) == nil or shape[1] ~= nil then
        return nil
    end
    for _, name in sortedNames(fields) do
        local here = if path == "" then name else `{path}.{name}`
        if shape[name] == nil then
            if not optional[here] then
                return here
            end
            continue
        end
        local inner = findField(fields[name], shape[name], here, optional)
        if inner ~= nil then
            return inner
        end
    end
    return nil
end

local function findUnknownKeys(
    record: RecordTypes.Record,
    registry: SliceTypes.Registry,
    options: SliceTypes.UnknownKeysOptions
): SliceTypes.UnknownKey?
    if registry.unknownSlices == "refuse" then
        for _, key in sortedKeys(record.data) do
            local lists = listsOf(registry, key)
            if lists == nil or (options.kind ~= nil and not holdsSlice(lists.kind, options.kind)) then
                return { slice = key, path = "" }
            end
        end
    end
    for _, key in registry.order do
        local entry = registry.slices[key]
        local value = options.values[key]
        if entry.unknownFields == "refuse" and entry.explain ~= nil and value ~= nil and record.data[key] ~= nil then
            local path = findField(value, entry.default, "", entry.optional)
            if path ~= nil then
                return { slice = key, path = path }
            end
        end
    end
    return nil
end

return findUnknownKeys
