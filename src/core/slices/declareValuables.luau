-- Declares the valuables of a slice (requirements A3, I1, design 35.7): what a player can buy,
-- trade or lose, by name. Each function of the game is called once on the default, through the
-- yield check (A12), and what it gives there fixes its kind for good: a number is an amount, a set
-- of ids `{ [string]: boolean }` holds unique items. A name adds up across slices, so it keeps one
-- kind in the whole registry. Raises on a name that is not text, on a value that is not a
-- function, on a function that raises, yields or gives neither kind on the default, and on a name
-- another slice declares with the other kind.
local SliceTypes = require("./SliceTypes")
local asTable = require("../../libraries/asTable")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")
local valuableKindOf = require("./valuableKindOf")

local KIND_WORDS: { [SliceTypes.ValuableKind]: string } = { amount = "an amount", unique = "a set of ids" }

local function declareValuables(registry: SliceTypes.Registry, entry: SliceTypes.Entry, valuables: unknown)
    if valuables == nil then
        return
    end
    local key = entry.key
    local given = asTable(valuables)
    if given == nil then
        error(`the valuables of slice "{key}" must be a table of names to functions`, 0)
    end
    local kinds = registry.valuableKinds or {}
    registry.valuableKinds = kinds
    -- In the order of the names, so the same declaration always fails the same way.
    local names: { string } = {}
    for name, measure in given do
        if type(name) ~= "string" or name == "" then
            error(`a valuable of slice "{key}" needs a name: a string that is not empty`, 0)
        elseif type(measure) ~= "function" then
            error(`the valuable "{name}" of slice "{key}" must be a function of the slice's data`, 0)
        end
        table.insert(names, name)
    end
    table.sort(names)
    for _, name in names do
        -- Checked above to be a function; its parameter is the slice's data, its type erased.
        local measure = given[name] :: (data: unknown) -> unknown
        local failure, measured = callGame(true, measure, entry.default)
        if failure ~= nil then
            error(
                `the valuable "{name}" of slice "{key}" could not be checked: its code {failureVerb(failure.kind)}: {failure.traceback}`,
                0
            )
        end
        local kind: SliceTypes.ValuableKind? = valuableKindOf(measured)
        if kind == nil then
            error(
                `the valuable "{name}" of slice "{key}" gives neither an amount (a number) nor a set of ids `
                    .. `(\{ [string]: boolean \}) on the default`,
                0
            )
        end
        local other = kinds[name]
        if other ~= nil and other ~= kind then
            error(
                `the valuable "{name}" of slice "{key}" is {KIND_WORDS[kind]}, and another slice declares it as `
                    .. `{KIND_WORDS[other]}: a name adds up across slices, so it keeps one kind`,
                0
            )
        end
        kinds[name] = kind
        entry.valuables[name] = { kind = kind, measure = measure }
    end
end

return declareValuables
