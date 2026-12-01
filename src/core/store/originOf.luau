-- Where an operation or an update comes from (requirement A14): what its caller says, or, for the
-- game's own call, the origin `host.within` gives the running thread, such as a `receipt` while
-- the receipts module grants a purchase.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")

local function originOf(context: SessionTypes.Context, given: PlayerDataTypes.Origin): PlayerDataTypes.Origin
    if given ~= "game" then
        return given
    end
    return context.origins[coroutine.running()] or "game"
end

return originOf
