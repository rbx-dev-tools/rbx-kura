-- The errors and warnings of a `textDocument/diagnostic` answer, each with its zero-based line and
-- its message on one line. Pure.
local CompletionFormat = require("./CompletionFormat")
local CompletionTypes = require("./CompletionTypes")
local asTable = require("../../src/libraries/asTable")

local function readDiagnostics(result: unknown): { CompletionTypes.Diagnostic }
    local answer = asTable(result)
    local items = if answer then asTable(answer.items) else nil
    local diagnostics: { CompletionTypes.Diagnostic } = {}
    local listed: { [unknown]: unknown } = items or {}
    for _, entry in listed do
        local item = asTable(entry)
        local range = if item then asTable(item.range) else nil
        local start = if range then asTable(range.start) else nil
        local line = if start then start.line else nil
        local message = if item then item.message else nil
        local severity = if item then item.severity else nil
        if
            type(line) == "number"
            and type(message) == "string"
            and type(severity) == "number"
            and severity <= CompletionFormat.COUNTED_SEVERITY
        then
            table.insert(diagnostics, { line = line, message = string.gsub(message, "%s+", " "), severity = severity })
        end
    end
    return diagnostics
end

return readDiagnostics
