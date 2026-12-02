-- Puts a new value in every slice of a held record, all or nothing (design 31.9, 32.8): what a
-- reset and a restore share. `valueOf(key)` gives the new value of each slice the record holds; a
-- slice it gives nil for is left as it is. A slice a plug-in reserves (a transaction being
-- decided) refuses the whole change with its reason, before anything changes. The zones are not
-- touched: the purchase ids, the markers, what is on its way. Each slice that changed fires
-- `changed`, with no operation, and is logged for the replay check. It is not an update: no value
-- check refuses it. Never yields.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local changeRefusal = require("../session/changeRefusal")
local keepSlice = require("./keepSlice")
local logReplay = require("./logReplay")
local tellChanged = require("./tellChanged")

type Replaced = { key: string, old: unknown, new: unknown }

local function replaceSlices(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    valueOf: (key: string) -> unknown
): PlayerDataTypes.Reason?
    for _, key in context.slices.order do
        if session.data[key] ~= nil then
            local reserved: PlayerDataTypes.Reason? = changeRefusal(context, session, key, nil)
            if reserved ~= nil then
                return reserved
            end
        end
    end
    local replaced: { Replaced } = {}
    for _, key in context.slices.order do
        local old = session.data[key]
        local new = if old ~= nil then valueOf(key) else nil
        if new ~= nil then
            keepSlice(context, session, key, new)
            logReplay(context, session, { kind = "set", slice = key, after = new })
            table.insert(replaced, { key = key, old = old, new = new })
        end
    end
    for _, change in replaced do
        tellChanged(context, session, change.key, change.new, change.old, nil, nil)
    end
    return nil
end

return replaceSlices
