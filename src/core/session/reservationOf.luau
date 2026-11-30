-- Asks one plug-in whether it reserves a slice of a record (`Plugin.changeBlocked`): its reason,
-- or nil when it does not.
--
-- A plug-in that throws here refuses the change, with a reason of its own (`PLUGIN_FAILED`): the
-- doubt goes to the safe side, the error to the report with its stack, and the failure is
-- counted. It is not "Frozen": a lease reopens with the next saved write, a broken plug-in does
-- not, so whoever is refused must not wait for it as for something that passes.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")

local function reservationOf(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    plugin: PlayerDataTypes.Plugin,
    slice: string
): string?
    local blocked = plugin.changeBlocked
    if blocked == nil then
        return nil
    end
    local reason: string? = nil
    local problem: string? = nil
    xpcall(function()
        reason = blocked(session.handle, slice)
    end, function(raised: unknown)
        problem = debug.traceback(tostring(raised), 2)
    end)
    if problem ~= nil then
        context.services.report.count("plugin.changeBlockedFailed", 1)
        context.raise(`changeBlocked of the plug-in "{plugin.name}": {problem}`)
        return SessionFormat.PLUGIN_FAILED
    end
    return reason
end

return reservationOf
