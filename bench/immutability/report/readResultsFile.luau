-- Reads a results file of the study (the Lune pass or a run on the engine) from its JSON text,
-- trusting nothing of its shape: nil when it is not one.
local ImmutTypes = require("../ImmutTypes")
local asTable = require("../../../src/libraries/asTable")
local entries = require("../../cloud/entries")
local numberField = require("../../fakes/numberField")

local function readResultsFile(json: string, decode: (json: string) -> unknown): ImmutTypes.ResultsFile?
    local ok, decoded = pcall(decode, json)
    local fields = if ok then asTable(decoded) else nil
    local records = if fields then asTable(fields.records) else nil
    local suite = if fields then fields.suite else nil
    if fields == nil or records == nil or typeof(suite) ~= "string" then
        return nil
    end
    local tasks: { ImmutTypes.TaskRun } = {}
    for _, entry in entries(fields.tasks) do
        local run = asTable(entry)
        if run ~= nil then
            local problem = run.error
            table.insert(tasks, {
                state = tostring(run.state),
                error = if typeof(problem) == "string" then problem else nil,
                seconds = numberField(run, "seconds", 0),
            })
        end
    end
    local list: { unknown } = {}
    for index = 1, #records do
        table.insert(list, records[index])
    end
    return { suite = suite, simulated = fields.simulated == true, tasks = tasks, records = list }
end

return readResultsFile
