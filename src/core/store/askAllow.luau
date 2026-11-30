-- Asks the game's `allow` hooks about an operation or a plain update, before it runs (requirement
-- A14): the first reason refuses it. A hook that raises is reported and refuses nothing it did not
-- decide. No hook, no cost: the request is only built when one listens.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local safeRun = require("../../libraries/safeRun")

local function askAllow(context: SessionTypes.Context, request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
    for _, hook in table.clone(context.allowHooks) do
        local reason: PlayerDataTypes.Reason? = nil
        local failure = safeRun(function()
            reason = hook(request)
        end)
        if failure ~= nil then
            context.raise(`an allow hook raised and refused nothing: {failure.traceback}`)
        elseif reason ~= nil then
            return reason
        end
    end
    return nil
end

return askAllow
