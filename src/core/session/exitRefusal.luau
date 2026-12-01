-- Why value may not leave a record now, or nil when it may (requirements P2, A9): the server is
-- closing, the local lease is not open (`exitsOpen`, the whole rule of the lease), or a plug-in
-- closes the exits for its own reason: a switch, a pending transaction, a support freeze (design
-- 7.3). `slice` asks for one slice; nil asks for the record as a whole.
--
-- Computed at the call, like the lease. A plug-in that throws here closes the exits: the doubt
-- goes to the safe side, and the error to the report.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local exitsOpen = require("./exitsOpen")
local safeRun = require("../../libraries/safeRun")

local function exitRefusal(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    slice: string?
): PlayerDataTypes.Reason?
    if context.closing then
        return "Closing"
    elseif not exitsOpen(context, session) then
        return "Frozen"
    end
    for _, plugin in context.plugins do
        local blocked = plugin.exitBlocked
        if blocked ~= nil then
            local reason: PlayerDataTypes.Reason? = nil
            local failure = safeRun(function()
                reason = blocked(session.handle, slice)
            end)
            if failure ~= nil then
                context.raise(`exitBlocked of the plug-in "{plugin.name}": {failure.traceback}`)
                return "Frozen"
            elseif type(reason) == "string" then
                return reason
            elseif reason ~= nil and reason ~= false then
                -- Not a reason: a hook that answers `true` or a table refuses nothing, and says so.
                context.raise(`a hook answered {tostring(reason)}, which is not a reason: ignored`)
            end
        end
    end
    return nil
end

return exitRefusal
