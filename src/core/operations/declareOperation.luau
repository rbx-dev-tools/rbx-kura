-- Declares a named operation in the registry of an instance (requirement A4). The name is unique
-- in the game, and the slice must be one this instance declared.
local OperationTypes = require("./OperationTypes")
local SliceTypes = require("../slices/SliceTypes")

local function declareOperation(
    operations: OperationTypes.Registry,
    slices: SliceTypes.Registry,
    definition: OperationTypes.Definition
): OperationTypes.Entry
    local name = definition.name
    if type(name) ~= "string" or name == "" then
        error("an operation needs a name: a string that is not empty", 0)
    elseif operations[name] ~= nil then
        error(
            `the operation "{name}" is declared twice: at {operations[name].site or "?"} and at {definition.site or "?"}`,
            0
        )
    elseif slices.slices[definition.slice] == nil then
        error(`the operation "{name}" names the slice "{definition.slice}", which is not declared`, 0)
    end
    local entry: OperationTypes.Entry = {
        name = name,
        slice = definition.slice,
        run = definition.run,
        category = definition.category,
        once = definition.once,
        marker = definition.marker,
        site = definition.site,
        writes = definition.writes,
    }
    operations[name] = entry
    return entry
end

return declareOperation
