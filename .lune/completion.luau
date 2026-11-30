-- Checks that a developer gets completion and type errors on every value the library hands out,
-- under both type solvers, with no annotation (requirement A16): `lune run completion`. It starts
-- `luau-lsp lsp` once per solver (`LUAU_LSP` names another program), opens each fixture of
-- `bench/completion`, asks for completion, hover and diagnostics at its marks, and checks them
-- against `completionCases.luau`. `lune run completion -- --table` also prints every answer as a
-- markdown table. Exits with 1 when a mark or a fixture fails.
local CompletionTypes = require("../bench/completion/CompletionTypes")
local checkAnswer = require("../bench/completion/checkAnswer")
local completionCases = require("../bench/completion/completionCases")
local createLspClient = require("../bench/completion/createLspClient")
local probeFixture = require("../bench/completion/probeFixture")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local SOLVERS: { CompletionTypes.Solver } = { "old", "new" }

local function rootUri(): string
    local path = string.gsub(string.gsub(process.cwd, "\\", "/"), "/$", "")
    return if string.sub(path, 1, 1) == "/" then `file://{path}` else `file:///{path}`
end

local function cell(text: string): string
    return (string.gsub(text, "|", "\\|"))
end

-- What a row shows of the items offered: all of them when they are few, else the expected ones
-- among them and how many others (inside a table, luau-lsp also offers every global and module).
local function summarise(items: { string }, expected: { string }?): string
    if #items == 0 then
        return "none"
    elseif #items <= 16 then
        return table.concat(items, ", ")
    end
    local found: { string } = {}
    local wanted: { string } = expected or {}
    for _, label in wanted do
        if table.find(items, label) then
            table.insert(found, label)
        end
    end
    local shown = if #found > 0 then table.concat(found, ", ") else "none of them"
    return `{shown} (and {#items - #found} others)`
end

local wantsTable = table.find(process.args, "--table") ~= nil
local root = rootUri()
-- The answers of each solver, in the order of SOLVERS.
local results: { { CompletionTypes.FixtureAnswer } } = {}
for _, solver: CompletionTypes.Solver in SOLVERS do
    local client: CompletionTypes.Client? = nil
    local answers: { CompletionTypes.FixtureAnswer } = {}
    local failure: string? = nil
    xpcall(function()
        local started = createLspClient(solver, root)
        client = started
        for _, fixture in completionCases do
            table.insert(answers, probeFixture(started, solver, root, fixture))
        end
    end, function(problem: unknown)
        failure = debug.traceback(tostring(problem))
    end)
    if client ~= nil then
        client.close(failure == nil)
    end
    if failure ~= nil then
        stdio.write(`the {solver} solver run failed: {failure}\n`)
        process.exit(1)
    end
    table.insert(results, answers)
end

-- Checks every answer and prints the report; the number of checks that failed.
local function report(): number
    local failed, passed = 0, 0
    local rows: { string } = {}
    for index, fixture in completionCases do
        stdio.write(`{fixture.path}\n`)
        for at, solver: CompletionTypes.Solver in SOLVERS do
            local clean = results[at][index].clean
            if #clean > 0 then
                failed += 1
                stdio.write(`  FAIL  {solver} solver: the fixture as it is on disk is not clean\n`)
                for _, diagnostic in clean do
                    stdio.write(`        line {diagnostic.line + 1}: {diagnostic.message}\n`)
                end
            else
                passed += 1
                stdio.write(`  ok    the fixture as it is on disk analyses clean ({solver} solver)\n`)
            end
        end
        for _, case in fixture.cases do
            local expectedItems = case.expect.items
            local expected = if expectedItems then `{case.what}: {table.concat(expectedItems, ", ")}` else case.what
            local cells: { string } = { `\`{case.marker}\``, cell(expected) }
            for at, solver: CompletionTypes.Solver in SOLVERS do
                local answer = results[at][index].answers[case.marker]
                local problems = checkAnswer(case, solver, answer)
                if #problems == 0 then
                    passed += 1
                    stdio.write(`  ok    {case.marker} ({solver} solver)\n`)
                else
                    failed += 1
                    stdio.write(`  FAIL  {case.marker} ({solver} solver): {table.concat(problems, "; ")}\n`)
                end
                local expectation = (if solver == "new" then case.new else case.old) or case.expect
                local shown = "-"
                if answer ~= nil and #answer.diagnostics > 0 then
                    -- The error the case looks for, when it is there.
                    local wanted = expectation.error
                    local message = answer.diagnostics[1].message
                    for _, diagnostic in answer.diagnostics do
                        if wanted and string.find(diagnostic.message, wanted, 1, true) then
                            message = diagnostic.message
                        end
                    end
                    shown = `error: {message}`
                elseif answer ~= nil then
                    shown = summarise(answer.items, expectation.items)
                end
                table.insert(cells, cell(if #problems == 0 then shown else `**{shown}**`))
            end
            local old, new = results[1][index].answers[case.marker], results[2][index].answers[case.marker]
            local oldHover = if old and old.hover then old.hover else "-"
            local newHover = if new and new.hover then new.hover else "-"
            local hover = if oldHover == newHover then oldHover else `{oldHover} / {newHover}`
            table.insert(cells, cell(if hover == "-" then hover else `\`{hover}\``))
            table.insert(rows, `| {table.concat(cells, " | ")} |`)
        end
    end

    if wantsTable then
        stdio.write(
            "\n| Mark | Expected | Old solver | LuauSolverV2 | Hover (old / new when they differ) |\n|---|---|---|---|---|\n"
        )
        stdio.write(table.concat(rows, "\n") .. "\n")
    end
    stdio.write(`\n{passed} passed, {failed} failed\n`)
    return failed
end

-- Every way out goes through `process.exit`: after an error, what is left of a language server
-- would keep Lune running.
local failures: number? = nil
xpcall(function()
    failures = report()
end, function(problem: unknown)
    stdio.write(`the report failed: {debug.traceback(tostring(problem))}\n`)
end)
process.exit(if failures == 0 then 0 else 1)
