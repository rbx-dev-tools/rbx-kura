-- Declares a record migration in the registry of an instance (requirement S6, design 24.2). Raises
-- on a declaration that cannot work: no name, a name used twice or that a migration of a slice it
-- touches already uses, a slice it writes that is not declared, a slice it removes that this build
-- still declares, or totals missing where a slice it writes declares some.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")

local function declareRecordMigration(registry: SliceTypes.Registry, definition: PlayerDataTypes.RecordMigration)
    local name = definition.name
    if type(name) ~= "string" or name == "" or string.find(name, SliceFormat.MIGRATION_SEPARATOR, 1, true) then
        error("a record migration needs a name: a string that is not empty and holds no slash", 0)
    end
    local declared: { PlayerDataTypes.RecordMigration } = registry.recordMigrations or {}
    for _, other in declared do
        if other.name == name then
            error(`the record migration "{name}" is declared twice`, 0)
        end
    end
    if #definition.reads == 0 then
        error(`the record migration "{name}" reads no slice`, 0)
    end
    local totals = definition.totals
    for _, key in definition.writes do
        local entry = registry.slices[key]
        if entry == nil then
            error(`the record migration "{name}" writes the slice "{key}", which is not declared before it`, 0)
        elseif totals == nil and next(entry.totals) ~= nil then
            error(`the record migration "{name}" writes the slice "{key}", which declares totals: give it totals`, 0)
        end
    end
    for _, key in definition.reads do
        if registry.slices[key] ~= nil and table.find(definition.writes, key) == nil then
            error(`the record migration "{name}" removes the slice "{key}", which this build still declares`, 0)
        end
    end
    for _, keys in { definition.reads, definition.writes } do
        for _, key in keys do
            local entry = registry.slices[key]
            local steps: { PlayerDataTypes.Migration } = if entry then entry.migrations else {}
            for _, migration in steps do
                if migration.name == name then
                    error(`the record migration "{name}" has the name of a migration of slice "{key}"`, 0)
                end
            end
        end
    end
    local loses: { [string]: boolean } = definition.loses or {}
    for lost in loses do
        if totals == nil or totals[lost] == nil then
            error(`the record migration "{name}" may lose the total "{lost}", which it does not measure`, 0)
        end
    end
    table.insert(declared, definition)
    registry.recordMigrations = declared
end

return declareRecordMigration
