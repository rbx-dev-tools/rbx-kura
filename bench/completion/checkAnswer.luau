-- What is wrong with what luau-lsp answered at one mark under one solver, against what its case
-- expects there (requirement A16): the list of problems, empty when the mark passes. Pure.
local CompletionTypes = require("./CompletionTypes")

local function checkAnswer(
    case: CompletionTypes.Case,
    solver: CompletionTypes.Solver,
    answer: CompletionTypes.Answer?
): { string }
    if answer == nil then
        return { `the fixture has no mark "{case.marker}"` }
    end
    local expected = (if solver == "new" then case.new else case.old) or case.expect
    local problems: { string } = {}
    local offered: { [string]: boolean } = {}
    for _, label in answer.items do
        offered[label] = true
    end
    local wantedItems: { string } = expected.items or {}
    for _, label in wantedItems do
        if not offered[label] then
            table.insert(problems, `"{label}" is not offered`)
        end
    end
    if expected.exact and expected.items and #answer.items ~= #expected.items then
        table.insert(problems, `{#answer.items} items offered, {#expected.items} expected`)
    end
    local hover = answer.hover
    if expected.hover and (hover == nil or not string.find(hover, expected.hover, 1, true)) then
        table.insert(problems, `the hover "{hover or "none"}" does not show "{expected.hover}"`)
    end
    local errors: { string } = {}
    for _, diagnostic in answer.diagnostics do
        if diagnostic.severity == 1 then
            table.insert(errors, diagnostic.message)
        end
    end
    local wanted = expected.error
    if wanted then
        local found = false
        for _, message in errors do
            found = found or string.find(message, wanted, 1, true) ~= nil
        end
        if not found then
            table.insert(problems, `no error shows "{wanted}" ({#errors} errors)`)
        end
    end
    if expected.noError and #errors > 0 then
        table.insert(problems, `{#errors} errors where none was expected: {errors[1]}`)
    end
    return problems
end

return checkAnswer
