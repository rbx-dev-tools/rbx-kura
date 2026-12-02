-- Why value may not move out of a record now, or nil when it may (requirements P2, A9): the server
-- is closing or the local lease is not confirmed (`leaseRefusal`), or a plug-in blocks moves for
-- its own reason (`moveBlocked`): a switch, a pending transaction, a support hold (design 7.3).
-- `slice` asks for one slice; nil asks for the record as a whole.
--
-- Computed at the call, like the lease. A plug-in that throws or yields here blocks the move: the
-- doubt goes to the safe side, and the error to the report with its stack.
local KuraTypes = require("../../KuraTypes")
local ReasonFormat = require("../store/ReasonFormat")
local SessionTypes = require("./SessionTypes")
local askHook = require("./askHook")
local leaseRefusal = require("./leaseRefusal")

local function moveRefusal(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    slice: string?
): KuraTypes.Reason?
    local closed: KuraTypes.Reason? = leaseRefusal(context, session)
    if closed ~= nil then
        return closed
    end
    for _, plugin in context.plugins do
        local blocked = plugin.moveBlocked
        if blocked ~= nil then
            local answer = askHook(
                context.detectYields,
                context.raise,
                `moveBlocked of the plug-in "{plugin.name}"`,
                function(): KuraTypes.Reason?
                    return blocked(session.handle, slice)
                end,
                ReasonFormat.BLOCK
            )
            if answer.raised then
                return "NotConfirmed"
            elseif answer.reason ~= nil then
                return answer.reason
            end
        end
    end
    return nil
end

return moveRefusal
