-- Reads one page of a task's logs: the lines it printed, in order, and the token of the next page
-- when there is one. Open Cloud gives the lines as structured messages or as plain strings,
-- depending on the view asked for; both are read.
local asTable = require("../../src/libraries/asTable")
local decodeJson = require("./decodeJson")
local entries = require("./entries")

local function parseTaskLogs(body: string): ({ string }, string?)
    local lines: { string } = {}
    local fields = decodeJson(body)
    if fields == nil then
        return lines, nil
    end

    for _, entry in entries(fields.luauExecutionSessionTaskLogs) do
        local log = asTable(entry)
        if log == nil then
            continue
        end
        for _, structured in entries(log.structuredMessages) do
            local held = asTable(structured)
            local message = if held then held.message else nil
            if typeof(message) == "string" then
                table.insert(lines, message)
            end
        end
        if log.structuredMessages == nil then
            for _, message in entries(log.messages) do
                if typeof(message) == "string" then
                    table.insert(lines, message)
                end
            end
        end
    end

    local token = fields.nextPageToken
    return lines, if typeof(token) == "string" and token ~= "" then token else nil
end

return parseTaskLogs
