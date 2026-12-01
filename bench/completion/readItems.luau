-- The labels of a `textDocument/completion` answer (a list, or `{ items }`), sorted, without the
-- kinds the report leaves out. Pure.
local CompletionFormat = require("./CompletionFormat")
local asTable = require("../../src/libraries/asTable")

local function readItems(result: unknown): { string }
    local answer = asTable(result)
    if answer == nil then
        return {}
    end
    local list = asTable(answer.items) or answer
    local labels: { string } = {}
    for _, entry in list do
        local item = asTable(entry)
        local label = if item then item.label else nil
        local kind = if item then item.kind else nil
        if type(label) == "string" and not (type(kind) == "number" and CompletionFormat.LEFT_OUT_KINDS[kind]) then
            table.insert(labels, label)
        end
    end
    table.sort(labels)
    return labels
end

return readItems
