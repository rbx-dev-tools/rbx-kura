-- What a support call answered, as the fields of an event: ok, its reason and detail, and the
-- seconds it took.
local CoreRunTypes = require("../CoreRunTypes")
local asTable = require("../../../src/libraries/asTable")

-- The answers of the calls differ by their reasons (`ResultOf<_, RestoreReason>`, ...), and a field
-- of a table type is invariant: each is read as a plain table. The place this role runs in mounts
-- `src` and the real-core bench only, so no helper of `bench/libraries` is required here.
local function answerFields(result: unknown, started: number, stage: CoreRunTypes.Stage): CoreRunTypes.Fields
    local fields = asTable(result)
    local ok = fields ~= nil and fields.ok == true
    local detail = if fields ~= nil then fields.detail else nil
    return {
        ok = ok,
        reason = if ok or fields == nil then (if ok then nil else "none") else tostring(fields.reason),
        detail = if ok or detail == nil then nil else tostring(detail),
        seconds = stage.elapsed() - started,
    }
end

return answerFields
