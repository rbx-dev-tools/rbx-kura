-- Asks the game's `allow` hooks about an operation or a plain update, before it runs (requirement
-- A14): the first reason refuses it. A hook that raises or yields (A12) is reported and refuses
-- nothing it did not decide. No hook, no cost: the request is only built when one listens.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local runGame = require("../../libraries/runGame")

local function askAllow(context: SessionTypes.Context, request: PlayerDataTypes.Request): PlayerDataTypes.Reason?
    for _, hook in table.clone(context.allowHooks) do
        local reason: PlayerDataTypes.Reason? = nil
        local failure = runGame(context.detectYields, function()
            reason = hook(request)
        end)
        if failure ~= nil then
            local how = if failure.kind == "Yielded" then "yielded" else "raised"
            context.raise(`an allow hook {how} and refused nothing: {failure.traceback}`)
        elseif type(reason) == "string" then
            return reason
        elseif reason ~= nil and reason ~= false then
            -- Not a reason: a hook that answers `true` or a table refuses nothing, and says so.
            context.raise(`a hook answered {tostring(reason)}, which is not a reason: ignored`)
        end
    end
    return nil
end

return askAllow
