-- Reads a Luau execution task out of Open Cloud's answer, or nil when the answer is not one.
local CloudTypes = require("./CloudTypes")
local asTable = require("../../src/libraries/asTable")
local decodeJson = require("./decodeJson")
local entries = require("./entries")

local function parseTask(body: string): CloudTypes.Task?
    local fields = decodeJson(body)
    if fields == nil then
        return nil
    end
    local path, state = fields.path, fields.state
    if typeof(path) ~= "string" or typeof(state) ~= "string" then
        return nil
    end

    local results: { unknown } = {}
    local output = asTable(fields.output)
    for _, value in entries(if output then output.results else nil) do
        table.insert(results, value)
    end

    local problem: string? = nil
    local failure = asTable(fields.error)
    if failure ~= nil then
        local code, message = failure.code, failure.message
        problem = `{if typeof(code) == "string" then code else "UNKNOWN"}: `
            .. (if typeof(message) == "string" then message else "no message")
    end
    return { path = path, state = state, results = results, error = problem }
end

return parseTask
