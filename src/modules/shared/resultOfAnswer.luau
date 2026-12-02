-- The status and the result of a `Pending` for what the key answered about one operation (design
-- 34.2): done when applied, failed with the refusal, unresolved with `Unresolved` when it may have
-- applied before its writer left the log.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedTypes = require("./SharedTypes")

local function resultOfAnswer(answer: SharedTypes.Answer): (PlayerDataTypes.PendingStatus, PlayerDataTypes.Result<nil>)
    if answer.kind == "applied" then
        return "done", { ok = true, value = nil }
    elseif answer.kind == "refused" then
        return "failed", { ok = false, reason = answer.refusal.reason, detail = answer.refusal.detail }
    end
    return "unresolved", { ok = false, reason = "Unresolved", detail = answer.floor }
end

return resultOfAnswer
