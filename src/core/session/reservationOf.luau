-- Asks one plug-in whether it reserves a slice of a record (`Plugin.changeBlocked`): its reason,
-- or nil when it does not.
--
-- A slice that receives a retired slice by a move (S6) is asked under each old name as well: a
-- reservation stored before the rename, such as a transaction prepared by an older build that
-- names the old key (`meta.tx.pending`), still holds on the data, which now lives under the new
-- one. Its steps then apply there, and nothing else changes it before they do.
--
-- A plug-in that throws or yields here refuses the change, with a reason of its own
-- ("PluginFailed"): the doubt goes to the safe side, the error to the report with its stack
-- (`askHook`), and the failure is counted. It is not "NotConfirmed": a lease is confirmed again
-- by the next saved write, a broken plug-in is not, so whoever is refused must not wait for it as
-- for something that passes.
local KuraTypes = require("../../KuraTypes")
local ReasonFormat = require("../store/ReasonFormat")
local SessionTypes = require("./SessionTypes")
local askHook = require("./askHook")

local function reservationOf(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    plugin: KuraTypes.Plugin,
    slice: string
): KuraTypes.Reason?
    local blocked = plugin.changeBlocked
    if blocked == nil then
        return nil
    end
    local seal = context.slices.seal
    local names: { string } = { slice }
    if seal ~= nil and seal.renamedFrom[slice] ~= nil then
        table.move(seal.renamedFrom[slice], 1, #seal.renamedFrom[slice], 2, names)
    end
    for _, name in names do
        local answer = askHook(
            context.detectYields,
            context.raise,
            `changeBlocked of the plug-in "{plugin.name}"`,
            function(): KuraTypes.Reason?
                return blocked(session.handle, name)
            end,
            ReasonFormat.BLOCK
        )
        if answer.raised then
            context.services.report.count("plugin.changeBlockedFailed", 1)
            return "PluginFailed"
        elseif answer.reason ~= nil then
            return answer.reason
        end
    end
    return nil
end

return reservationOf
