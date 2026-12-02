-- Runs every `<name>.spec.luau` under `bench/`, `src/`, `modules/` and `tools/`:
--
--   lune run spec                               every spec file
--   lune run spec -- <text>                     the spec files whose path contains the text
--   lune run spec -- --watchdog <seconds>       how long a file may stay suspended (120 by default)
--   lune run spec -- --root <folder>            the spec files under one folder instead
--
-- A spec file returns one function that takes the spec table and declares its tests. The folder
-- `bench/spec/fixtures` holds spec files of the runner's own spec and is skipped, unless named by
-- `--root`; other folders named `fixtures` are collected.
--
-- The run ends with the summary line, and the exit code says what it holds (`SpecFormat.EXIT`):
-- 0 when every file finished and every test passed, 1 when a test failed, 3 when a file did not
-- finish (an error escaped every test, or the watchdog gave up on a thread still suspended), each
-- such file listed under the summary, and 2 for an unknown option or when no spec file matched.
-- On success the script does not call `process.exit`: Lune ends when nothing is left to run, and
-- exits with 1 if a thread a test spawned threw after its test had passed.
local SpecFormat = require("../bench/spec/SpecFormat")
local collectSpecFiles = require("../bench/spec/collectSpecFiles")
local fs = require("@lune/fs")
local process = require("@lune/process")
local runSpecFiles = require("../bench/spec/runSpecFiles")
local specExitCode = require("../bench/spec/specExitCode")
local stdio = require("@lune/stdio")

local function refuse(message: string): never
    stdio.ewrite(message .. "\n")
    return process.exit(SpecFormat.EXIT.refused)
end

local filter: string? = nil
local root: string? = nil
local watchdogSeconds = SpecFormat.WATCHDOG_SECONDS
local index = 1
while index <= #process.args do
    local argument = process.args[index]
    local value = process.args[index + 1]
    if argument == "--" then
        index += 1
    elseif argument == "--root" and value ~= nil then
        root = value
        index += 2
    elseif argument == "--watchdog" and tonumber(value) ~= nil then
        watchdogSeconds = tonumber(value) or watchdogSeconds
        index += 2
    elseif string.sub(argument, 1, 2) == "--" or filter ~= nil then
        refuse(`unknown or incomplete argument "{argument}": see the head of .lune/spec.luau`)
    else
        filter = argument
        index += 1
    end
end

local everything: { string } = {}
local folders: { string } = if root then { root } else { "bench", "src", "modules", "tools" }
for _, folder in folders do
    if fs.isDir(folder) then
        collectSpecFiles(folder, everything)
    elseif root ~= nil then
        refuse(`no folder {folder}`)
    end
end
local paths: { string } = {}
for _, path in everything do
    if filter == nil or string.find(path, filter, 1, true) then
        table.insert(paths, path)
    end
end
if #paths == 0 then
    refuse(`no spec file matches "{filter or ""}"`)
end

-- `require` by a path only known at run time. The analysis resolves every `require` it can see,
-- so it is called through a variable; the runner checks what the file returns.
local load: (path: string) -> unknown = require
local summary = runSpecFiles(paths, {
    load = function(path: string): unknown
        -- The path is relative to the repository root; Lune resolves it from this file.
        return load(`../{string.sub(path, 1, -6)}`)
    end,
    watchdogSeconds = watchdogSeconds,
    write = function(text: string)
        stdio.write(text)
    end,
})

local unfinishedTests = summary.started - summary.passed - summary.failed
stdio.write(
    `\n{summary.passed} passed, {summary.failed} failed, {unfinishedTests} unfinished, `
        .. `of {summary.started} tests started in {summary.files} files\n`
)
if #summary.unfinished > 0 then
    stdio.write(`{#summary.unfinished} files did not finish:\n`)
    for _, run in summary.unfinished do
        stdio.write(`  {run.path} ({run.phase})\n`)
    end
end
local code = specExitCode(summary)
if code ~= SpecFormat.EXIT.passed then
    -- A file left suspended in `require` would keep Lune running for ever: end here.
    process.exit(code)
end
