-- Runs the valuables of a slice on one of its values (requirements A3, I1, design 35.4): each
-- amount, and the ids each unique valuable holds (those set to true). Raises when a valuable gives
-- another kind than its declaration gave, and when one id is held by two valuables of the slice:
-- the caller runs it as game code, so the raise refuses the change with nothing kept.
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")
local valuableKindOf = require("./valuableKindOf")

local KIND_WORDS: { [SliceTypes.ValuableKind]: string } = { amount = "an amount", unique = "a set of ids" }

local function measureValuables(entry: SliceTypes.Entry, data: unknown): SliceTypes.Measure
    local amounts: { [string]: number } = {}
    local uniques: { [string]: { [string]: boolean } } = {}
    local owners: { [string]: string } = {}

    local function changed(name: string, declared: SliceTypes.ValuableKind, value: unknown): string
        local gave: SliceTypes.ValuableKind? = valuableKindOf(value)
        local what = if gave ~= nil then KIND_WORDS[gave] else `neither kind (a {typeof(value)})`
        return `the valuable "{name}" of slice "{entry.key}" gave {what}, where its declaration gave `
            .. `{KIND_WORDS[declared]}: the kind of a valuable never changes`
    end

    for name, valuable in entry.valuables do
        local value = valuable.measure(data)
        local set = asTable(value)
        if valuable.kind == "amount" then
            if type(value) ~= "number" or value ~= value then
                error(changed(name, "amount", value), 0)
            end
            amounts[name] = value
        elseif set == nil then
            error(changed(name, "unique", value), 0)
        else
            local held: { [string]: boolean } = {}
            for id, isHeld in set do
                if type(id) ~= "string" or type(isHeld) ~= "boolean" then
                    error(changed(name, "unique", value), 0)
                elseif isHeld then
                    local other = owners[id]
                    if other ~= nil then
                        error(
                            `the unique item "{id}" is held twice in slice "{entry.key}", by "{other}" and by "{name}"`,
                            0
                        )
                    end
                    owners[id] = name
                    held[id] = true
                end
            end
            uniques[name] = held
        end
    end
    return { amounts = amounts, uniques = uniques }
end

return measureValuables
