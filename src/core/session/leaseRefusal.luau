-- Why value may not move out of a record now by the rule of the core alone, or nil when it may
-- (requirements P2, E4): the server is closing ("Closing"), or the local lease is not confirmed
-- ("NotConfirmed", the whole rule of `leaseConfirmed`). The plug-ins are not asked: `moveRefusal`
-- asks them after this.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local leaseConfirmed = require("./leaseConfirmed")

local function leaseRefusal(context: SessionTypes.Context, session: SessionTypes.Session): PlayerDataTypes.Reason?
    if context.closing then
        return "Closing"
    elseif not leaseConfirmed(context, session) then
        return "NotConfirmed"
    end
    return nil
end

return leaseRefusal
