-- Asks one hook that answers a reason or nothing (requirement A14): a game's `allow`, a plug-in's
-- `allow` or `exitBlocked`. The answer is the reason it gave, or nil. A hook that raises, or that
-- yields when `detect` is on (A12), is reported with its stack to `raise`, and the caller learns it
-- through `raised` to decide what the doubt means; an answer that is not a reason (`true`, a table) refuses nothing, and is reported.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function askHook(
    detect: boolean,
    raise: (message: string) -> (),
    label: string,
    ask: () -> PlayerDataTypes.Reason?
): SessionTypes.HookAnswer
    local reason: PlayerDataTypes.Reason? = nil
    local failure = callGame(detect, function()
        reason = ask()
    end)
    if failure ~= nil then
        raise(`{label} {failureVerb(failure.kind)}: {failure.traceback}`)
        return { reason = nil, raised = true }
    end
    local answered: unknown = reason
    if type(answered) == "string" then
        return { reason = reason, raised = false }
    elseif answered ~= nil and answered ~= false then
        raise(`{label} answered {tostring(answered)}, which is not a reason: ignored`)
    end
    return { reason = nil, raised = false }
end

return askHook
