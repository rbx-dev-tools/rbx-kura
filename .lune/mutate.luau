-- Mutation testing of the transactions module, one mutant at a time. Run it from the repository
-- root, on a clean working tree:
--
--   lune run mutate -- count
--   lune run mutate -- show <n>
--   lune run mutate -- apply <n>
--
-- `apply` changes one line of one file of `src/modules/transactions` in place. The caller then
-- runs the specs (`lune run spec transactions`), which must fail, and puts the file back
-- (`git checkout -- src/modules/transactions`). A mutant may loop for ever: run the specs under a
-- time limit and a memory limit, and count a killed run as a caught mutant. The list is
-- `bench/transactions/mutants.luau`.
local fs = require("@lune/fs")
local mutants = require("../bench/transactions/mutants")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local FOLDER = "src/modules/transactions"

local function fail(message: string): never
    stdio.ewrite(message .. "\n")
    return process.exit(2)
end

local arguments: { string } = {}
for _, argument in process.args do
    if argument ~= "--" then
        table.insert(arguments, argument)
    end
end

local command = arguments[1]
if command == "count" then
    stdio.write(`{#mutants}\n`)
elseif command == "show" or command == "apply" then
    local index = tonumber(arguments[2])
    local mutant = if index ~= nil then mutants[index] else nil
    if mutant == nil then
        fail(`no mutant {arguments[2] or ""}: there are {#mutants}`)
    else
        local path = `{FOLDER}/{mutant.file}.luau`
        local source = string.gsub(fs.readFile(path), "\r\n", "\n")
        local first, last = string.find(source, mutant.old, 1, true)
        if first == nil or last == nil then
            fail(`mutant {index}: the text to change is not in {path}`)
        elseif string.find(source, mutant.old, last + 1, true) ~= nil then
            fail(`mutant {index}: the text to change is in {path} more than once`)
        else
            local model = if mutant.model ~= nil then ` [{mutant.model}]` else ""
            stdio.write(`{index} {mutant.file}{model}: {mutant.old}  =>  {mutant.new}\n`)
            if command == "apply" then
                fs.writeFile(path, string.sub(source, 1, first - 1) .. mutant.new .. string.sub(source, last + 1))
            end
        end
    end
else
    fail("usage: lune run mutate -- count | show <n> | apply <n>")
end
