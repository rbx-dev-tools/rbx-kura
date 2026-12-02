-- "ok", or the reason of a refusal, for the answer of any call (requirement A13), and `missing`
-- while there is no answer yet. A spec reads the answers of calls whose reasons differ
-- (`ResultOf<Session, LoadReason>`, `ApplyResult`, ...): a field of a table type is invariant, so
-- no one table type takes them all, and a generic helper is not inferred reliably by the new
-- solver of luau-lsp 1.69 across a whole analysis. The answer is read as a plain table.
local asTable = require("../../src/libraries/asTable")

local function answerReason(result: unknown, missing: string): string
    local fields = asTable(result)
    if fields == nil then
        return missing
    elseif fields.ok == true then
        return "ok"
    end
    return tostring(fields.reason)
end

return answerReason
