-- Runs every `<name>.spec.luau` under `bench/`, `src/` and `plugins/`: `lune run spec`, or
-- `lune run spec -- <part of a path>` to run the specs whose path contains the given text.
-- A spec file returns one function that takes the spec table and declares its tests. Exits with 1
-- when a test fails.
local SpecTypes = require("../bench/spec/SpecTypes")
local createExpect = require("../bench/spec/createExpect")
local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local function collect(directory: string, into: { string })
    local entries = fs.readDir(directory)
    table.sort(entries)
    for _, entry in entries do
        local path = `{directory}/{entry}`
        if fs.isDir(path) then
            collect(path, into)
        elseif string.sub(entry, -10) == ".spec.luau" then
            table.insert(into, path)
        end
    end
end

-- `require` by a path only known at run time. The analysis resolves every `require` it can see, so
-- it is called through a variable; what a spec file returns is checked below, hence `any`.
local load: (path: string) -> any = require

local filter = if process.args[1] == "--" then process.args[2] else process.args[1]
local paths: { string } = {}
collect("bench", paths)
for _, folder in { "src", "plugins" } do
    if fs.isDir(folder) then
        collect(folder, paths)
    end
end

local failed, passed = 0, 0
for _, path in paths do
    if filter == nil or string.find(path, filter, 1, true) then
        local results: { SpecTypes.Result } = {}
        local spec: SpecTypes.Spec = {
            test = function(name: string, body: (expect: SpecTypes.Expect) -> ())
                local message: string? = nil
                local expect = createExpect()
                local ok = xpcall(function()
                    body(expect)
                end, function(problem: unknown)
                    message = tostring(problem)
                end)
                table.insert(results, { name = name, ok = ok, message = message })
            end,
        }
        -- The path is only known at run time; Lune resolves it from this file.
        local returned = load(`../{string.sub(path, 1, -6)}`)
        if type(returned) ~= "function" then
            error(`{path} must return a function taking the spec table`)
        end
        local declare: (spec: SpecTypes.Spec) -> () = returned
        declare(spec)
        stdio.write(`{path}\n`)
        for _, result in results do
            if result.ok then
                passed += 1
                stdio.write(`  ok    {result.name}\n`)
            else
                failed += 1
                stdio.write(`  FAIL  {result.name}\n        {result.message}\n`)
            end
        end
    end
end

stdio.write(`\n{passed} passed, {failed} failed\n`)
process.exit(if failed > 0 then 1 else 0)
