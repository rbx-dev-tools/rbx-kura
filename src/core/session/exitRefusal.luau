-- Why value may not leave a record now, or nil when it may (requirements P2, A9): the server is
-- closing or the local lease is not open (`leaseRefusal`), or a plug-in closes the exits for its
-- own reason: a switch, a pending transaction, a support freeze (design 7.3). `slice` asks for
-- one slice; nil asks for the record as a whole.
--
-- Computed at the call, like the lease. A plug-in that throws here closes the exits: the doubt
-- goes to the safe side, and the error to the report.
local SessionTypes = require("./SessionTypes")
local leaseRefusal = require("./leaseRefusal")

local function exitRefusal(context: SessionTypes.Context, session: SessionTypes.Session, slice: string?): string?
    local closed = leaseRefusal(context, session)
    if closed ~= nil then
        return closed
    end
    for _, plugin in context.plugins do
        local blocked = plugin.exitBlocked
        if blocked ~= nil then
            local ok, reason = pcall(blocked, session.handle, slice)
            if not ok then
                context.raise(`exitBlocked of the plug-in "{plugin.name}": {tostring(reason)}`)
                return "Frozen"
            elseif type(reason) == "string" then
                return reason
            end
        end
    end
    return nil
end

return exitRefusal
