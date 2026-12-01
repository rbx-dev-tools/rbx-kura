-- Sets every slice of a held record back to what a new record of its kind starts with (A28,
-- design 31.9): the `studio` value in Studio when the slice gives one, else its default. All or
-- nothing: a slice a plug-in reserves (a transaction being decided) refuses the reset with its
-- reason, before anything changes. The zones are kept: the purchase ids, the markers, what is on
-- its way, so a reset never grants a purchase twice nor loses a transfer. Each slice that
-- changed fires `changed`, with no operation, and is logged for the replay check. Never yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local changeRefusal = require("../session/changeRefusal")
local deepCopy = require("../../libraries/deepCopy")
local keepSlice = require("./keepSlice")
local logReplay = require("./logReplay")
local tellChanged = require("./tellChanged")

type Reset = { key: string, old: unknown, new: unknown }

local function resetSession(context: SessionTypes.Context, session: SessionTypes.Session): PlayerDataTypes.Reason?
    for _, key in context.slices.order do
        if session.data[key] ~= nil then
            local reserved: PlayerDataTypes.Reason? = changeRefusal(context, session, key, nil)
            if reserved ~= nil then
                return reserved
            end
        end
    end
    local isStudio = context.services.server.isStudio
    local resets: { Reset } = {}
    for _, key in context.slices.order do
        local old = session.data[key]
        if old ~= nil then
            local entry = context.slices.slices[key]
            local new = deepCopy(if isStudio and entry.studio ~= nil then entry.studio else entry.default)
            keepSlice(context, session, key, new)
            logReplay(context, session, { kind = "set", slice = key, after = new })
            table.insert(resets, { key = key, old = old, new = new })
        end
    end
    for _, reset in resets do
        tellChanged(context, session, reset.key, reset.new, reset.old, nil, nil)
    end
    context.services.report.count("records.reset", 1)
    return nil
end

return resetSession
