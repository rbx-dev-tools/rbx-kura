-- Asks the game's `allow` hooks about an operation or a plain update, before it runs (requirement
-- A14): the first reason refuses it. A hook that raises or yields (A12) is reported and refuses
-- nothing it did not decide. No hook, no cost: the request is only built when one listens.
--
-- A credit, a receipt grant or a support order (`request.mandatory`, `isMandatory`) is asked about
-- too, so a game's logs and rules see it, but the answer is ignored and every hook is asked: it
-- completes a transfer another record already debited or a purchase already paid, or it is what
-- support decided (design 33.1). A refusal there could only hurt: a transient reason would leave
-- the entry waiting and block every later entry of its sender, another reason would park it, a
-- refused grant answers NotProcessedYet at every retry of the purchase, and a refused order is
-- lost to support. A reason given to a mandatory request is counted (`allow.ignored`).
local KuraTypes = require("../../KuraTypes")
local ReasonFormat = require("./ReasonFormat")
local SessionTypes = require("../session/SessionTypes")
local askHook = require("../session/askHook")

local function askAllow(context: SessionTypes.Context, request: KuraTypes.Request): KuraTypes.Reason?
    for _, hook in table.clone(context.allowHooks) do
        local answer = askHook(context.detectYields, context.raise, "an allow hook", function(): KuraTypes.Reason?
            return hook(request)
        end, ReasonFormat.ALLOW)
        if answer.reason ~= nil then
            if not request.mandatory then
                return answer.reason
            end
            context.services.report.count("allow.ignored", 1)
        end
    end
    return nil
end

return askAllow
