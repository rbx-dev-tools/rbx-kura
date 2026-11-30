-- A plain change of one slice, in memory, written by the next save (requirement A1). Never
-- yields. `edit` returns the new value, or nil to change nothing.
--
-- Value leaves through operations, not through updates (A3): an update that lowers a declared
-- total or drops a unique item raises with `strictUpdates` (Studio and tests), and elsewhere is
-- applied and counted, because refusing it in production would turn a missed test into a broken
-- game.
--
-- A slice a plug-in reserves is not changed at all (`changeRefusal`): the update is refused with
-- the reason of the plug-in, "Busy" for a pending transaction, and `edit` is not called.
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local changeRefusal = require("../session/changeRefusal")
local checkSlice = require("../slices/checkSlice")
local commitSlice = require("./commitSlice")
local measureTotals = require("../slices/measureTotals")

local function refuse(reason: string, detail: unknown?): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = detail, value = nil }
end

local function update(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    key: string,
    edit: StoreTypes.Edit
): StoreTypes.Outcome
    local session = context.held[id]
    if session == nil then
        return refuse("NotLoaded")
    elseif session.state ~= "Held" then
        return refuse("Releasing")
    end
    local reserved = changeRefusal(context, session, key, nil)
    if reserved ~= nil then
        return refuse(reserved)
    end
    local entry = context.slices.slices[key]
    local old = session.data[key]
    local new = edit(old)
    if new == nil then
        return refuse("Refused")
    end
    local reason, detail = checkSlice(entry, new)
    if reason ~= nil then
        return refuse(reason, detail)
    end
    if next(entry.totals) ~= nil or entry.uniques ~= nil then
        local before, after = measureTotals(entry, old), measureTotals(entry, new)
        local lowered: string? = nil
        for name, amount in before.totals do
            if (after.totals[name] or 0) < amount then
                lowered = `the total "{name}"`
            end
        end
        for unique in before.uniques do
            if not after.uniques[unique] then
                lowered = `the unique item "{unique}"`
            end
        end
        if lowered ~= nil then
            if context.strictUpdates then
                error(`an update of slice "{key}" lowers {lowered}: value leaves through an operation`, 0)
            end
            context.services.report.count("update.loweredTotal", 1)
        end
    end
    commitSlice(context, session, key, new, old, nil)
    return { ok = true, value = new }
end

return update
