-- Asks one plug-in whether it reserves a slice of a record (`Plugin.changeBlocked`): its reason,
-- or nil when it does not.
--
-- A plug-in that throws or yields here refuses the change, with a reason of its own
-- ("PluginFailed"): the doubt goes to the safe side, the error to the report with its stack
-- (`askHook`), and the failure is counted. It is not "NotConfirmed": a lease is confirmed again
-- by the next saved write, a broken plug-in is not, so whoever is refused must not wait for it as
-- for something that passes.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local askHook = require("./askHook")

local function reservationOf(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    plugin: PlayerDataTypes.Plugin,
    slice: string
): PlayerDataTypes.Reason?
    local blocked = plugin.changeBlocked
    if blocked == nil then
        return nil
    end
    local answer = askHook(
        context.detectYields,
        context.raise,
        `changeBlocked of the plug-in "{plugin.name}"`,
        function(): PlayerDataTypes.Reason?
            return blocked(session.handle, slice)
        end
    )
    if answer.raised then
        context.services.report.count("plugin.changeBlockedFailed", 1)
        return "PluginFailed"
    end
    return answer.reason
end

return reservationOf
