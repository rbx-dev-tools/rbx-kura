-- The strict type analysis of the repository's own Luau sources, under both type solvers:
--
--   lune run analyze            the old solver, then the new one
--   lune run analyze -- old     one solver only
--   lune run analyze -- new
--
-- Needs `luau-lsp` on the path and the Lune type definitions that `.luaurc` maps `@lune` to: run
-- `lune setup` once. The limits are the ones the games run their own analysis with. Any diagnostic
-- fails the run: exits with 1 when a solver reported one.
local asTable = require("../src/libraries/asTable")
local decodeJson = require("../bench/cloud/decodeJson")
local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

-- `src` joins the list the day it exists.
local SOURCES = { "src", "bench", ".lune" }
-- Third-party code, kept byte for byte (THIRD-PARTY.md).
local IGNORED = { "bench/reference/**" }
local SOLVERS = {
    { name = "old", flag = "--flag:LuauSolverV2=false" },
    { name = "new", flag = "--flag:LuauSolverV2=true" },
}
local LIMITS = {
    "--flag:LuauTypeInferIterationLimit=1000000",
    "--flag:LuauTypeInferRecursionLimit=1000000",
}

-- The folder `.luaurc` expects the Lune definitions in, with `~` replaced by the home folder.
local function typeDefinitions(): string?
    local config = decodeJson(fs.readFile(".luaurc"))
    local aliases = asTable(config and config.aliases)
    local path = aliases and aliases.lune
    if type(path) ~= "string" then
        return nil
    end
    local home = process.env.HOME or process.env.USERPROFILE or "~"
    return (string.gsub(path, "^~", home))
end

local function analyze(flag: string, sources: { string }): boolean
    local arguments = { "analyze", "--platform=standard", flag }
    table.move(LIMITS, 1, #LIMITS, #arguments + 1, arguments)
    for _, pattern in IGNORED do
        table.insert(arguments, "--ignore")
        table.insert(arguments, pattern)
    end
    table.move(sources, 1, #sources, #arguments + 1, arguments)

    local result = process.exec("luau-lsp", arguments)
    stdio.write(result.stdout)
    stdio.ewrite(result.stderr)
    -- A diagnostic is a line `path(line,column): ...`; the exit code alone lets a warning through.
    local reported = string.find(result.stdout, "%(%d+,%d+%): ") ~= nil
    return result.ok and not reported
end

local wanted = if process.args[1] == "--" then process.args[2] else process.args[1]
if wanted ~= nil and wanted ~= "old" and wanted ~= "new" then
    stdio.ewrite(`unknown solver "{wanted}": expected old or new\n`)
    process.exit(2)
end

local definitions = typeDefinitions()
if definitions ~= nil and not fs.isDir(definitions) then
    stdio.ewrite(`no Lune type definitions in {definitions}: run "lune setup" first\n`)
    process.exit(2)
end

local sources: { string } = {}
for _, source in SOURCES do
    if fs.isDir(source) then
        table.insert(sources, source)
    end
end

local failed = false
for _, solver in SOLVERS do
    if wanted == nil or wanted == solver.name then
        stdio.write(`{solver.name} solver: luau-lsp analyze {table.concat(sources, " ")}\n`)
        local clean = analyze(solver.flag, sources)
        stdio.write(`{solver.name} solver: {if clean then "no diagnostic" else "FAILED"}\n`)
        failed = failed or not clean
    end
end
process.exit(if failed then 1 else 0)
