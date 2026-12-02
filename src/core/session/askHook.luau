-- Asks one hook that answers a reason or nothing (requirement A14): a game's `allow`, a plug-in's
-- `allow` or `moveBlocked`. The answer is the reason it gave, or nil. A hook that raises, or that
-- yields when `detect` is on (A12), is reported with its stack to `raise`, and the caller learns it
-- through `raised` to decide what the doubt means; an answer that is not a reason (`true`, a table)
-- refuses nothing, and is reported. With `allowed`, the reasons that kind of hook may give
-- (`ReasonFormat.ALLOW`, `BLOCK`, requirement A13), any other string is reported and refuses
-- nothing: the call it would refuse could otherwise answer a reason its type does not list.
local KuraTypes = require("../../KuraTypes")
local SessionTypes = require("./SessionTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")

local function askHook<E>(
    detect: boolean,
    raise: (message: string) -> (),
    label: string,
    ask: () -> KuraTypes.Reason?,
    allowed: { E }?
): SessionTypes.HookAnswer
    local reason: KuraTypes.Reason? = nil
    local failure = callGame(detect, function()
        reason = ask()
    end)
    if failure ~= nil then
        raise(`{label} {failureVerb(failure.kind)}: {failure.traceback}`)
        return { reason = nil, raised = true }
    end
    local answered: unknown = reason
    local listed = allowed == nil
    if allowed ~= nil then
        for _, member in allowed do
            listed = listed or member == answered
        end
    end
    if type(answered) == "string" and listed then
        return { reason = reason, raised = false }
    elseif type(answered) == "string" then
        raise(`{label} answered "{answered}", which is not one of the reasons it may give: ignored (A13)`)
    elseif answered ~= nil and answered ~= false then
        raise(`{label} answered {tostring(answered)}, which is not a reason: ignored`)
    end
    return { reason = nil, raised = false }
end

return askHook
