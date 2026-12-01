-- Why value may not leave a record now by the rule of the core alone, or nil when it may
-- (requirements P2, E4): the server is closing ("Closing"), or the local lease is not open
-- ("Frozen", the whole rule of `exitsOpen`). The plug-ins are not asked: `exitRefusal` asks them
-- after this.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local exitsOpen = require("./exitsOpen")

local function leaseRefusal(context: SessionTypes.Context, session: SessionTypes.Session): PlayerDataTypes.Reason?
    if context.closing then
        return "Closing"
    elseif not exitsOpen(context, session) then
        return "Frozen"
    end
    return nil
end

return leaseRefusal
