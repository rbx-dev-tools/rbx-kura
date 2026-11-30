-- Declares a total of a slice (requirement A3): a quantity that is value, so an operation that
-- lowers it is a value exit. It is declared on the handle of the slice, where Luau types `measure`
-- with no annotation (A16), and before the first load, so no session ever ran without it. Raises
-- on a name taken twice, on a late declaration, on a measure that gives no number for the
-- default, and when a record migration declared earlier writes the slice with no totals of its
-- own (S6): it could then move value between slices uncounted.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("./SliceTypes")

local function declareTotal(
    entry: SliceTypes.Entry,
    name: string,
    measure: (data: unknown) -> number,
    loaded: boolean,
    recordMigrations: { PlayerDataTypes.RecordMigration }?
)
    if type(name) ~= "string" or name == "" then
        error(`a total of slice "{entry.key}" needs a name: a string that is not empty`, 0)
    elseif entry.totals[name] ~= nil then
        error(`the total "{name}" of slice "{entry.key}" is declared twice`, 0)
    elseif loaded then
        error(`the total "{name}" of slice "{entry.key}" is declared after the first load`, 0)
    end
    local moves: { PlayerDataTypes.RecordMigration } = recordMigrations or {}
    for _, moved in moves do
        if moved.totals == nil and table.find(moved.writes, entry.key) ~= nil then
            error(
                `the total "{name}" of slice "{entry.key}" is declared after the record migration "{moved.name}", which writes that slice and measures no totals: give it totals`,
                0
            )
        end
    end
    local measured: unknown = measure(entry.default)
    if type(measured) ~= "number" or measured ~= measured then
        error(`the total "{name}" of slice "{entry.key}" measures no number on the default`, 0)
    end
    entry.totals[name] = measure
end

return declareTotal
