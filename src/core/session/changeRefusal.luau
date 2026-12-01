-- Why a slice of a record may not change now, or nil when it may (design 11.1, 11.4): a plug-in
-- reserves it, as a transaction does for the slices of a future state it stored, from its
-- prepare until its steps are in memory. Asked for every change of a slice, whether or not value
-- leaves: a plain update, an operation, a `beforeSave` collector.
--
-- `owner` is the plug-in the change is made for, when it is the decided steps of that plug-in:
-- its own reservation does not stop them, every other plug-in's does.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local reservationOf = require("./reservationOf")

local function changeRefusal(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    slice: string,
    owner: PlayerDataTypes.Plugin?
): PlayerDataTypes.Reason?
    for _, plugin in context.plugins do
        if plugin ~= owner then
            local reason: PlayerDataTypes.Reason? = reservationOf(context, session, plugin, slice)
            if reason ~= nil then
                return reason
            end
        end
    end
    return nil
end

return changeRefusal
