-- Why a slice of a record may not change now, or nil when it may (design 11.1, 11.4): a plug-in
-- reserves it, as a transaction does for the slices of a future state it stored, from its
-- prepare to its resolution. Asked for every change of a slice, whether or not value leaves: a
-- plain update, an operation, a `beforeSave` collector.
--
-- A plug-in that throws here refuses the change: the doubt goes to the safe side, and the error
-- to the report.
local SessionTypes = require("./SessionTypes")

local function changeRefusal(context: SessionTypes.Context, session: SessionTypes.Session, slice: string): string?
    for _, plugin in context.plugins do
        local blocked = plugin.changeBlocked
        if blocked ~= nil then
            local reason: string? = nil
            local problem: string? = nil
            xpcall(function()
                reason = blocked(session.handle, slice)
            end, function(raised: unknown)
                problem = debug.traceback(tostring(raised), 2)
            end)
            if problem ~= nil then
                context.raise(`changeBlocked of the plug-in "{plugin.name}": {problem}`)
                return "Frozen"
            elseif reason ~= nil then
                return reason
            end
        end
    end
    return nil
end

return changeRefusal
