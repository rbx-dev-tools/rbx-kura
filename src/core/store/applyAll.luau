-- Applies named operations to one record, all or nothing, synchronously (requirements A1, A3,
-- A4). Every step runs on what the steps before it made; nothing is kept until all of them were
-- accepted. A single `apply` is one step.
--
-- Whether the change lets value out is measured on the whole: the differences of the totals are
-- added by name and a unique item that leaves one slice for another has not left the record. A
-- change that lowers a total or drops an item needs the exits open, or it is refused with
-- "Frozen" ("Closing" during a shutdown) and nothing changes.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local checkSlice = require("../slices/checkSlice")
local classifyFlow = require("../operations/classifyFlow")
local commitSlice = require("./commitSlice")
local exitsOpen = require("../session/exitsOpen")
local runOperation = require("../operations/runOperation")

local function refuse(reason: string, detail: unknown?): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = detail, value = nil }
end

local function applyAll(
    context: SessionTypes.Context,
    steps: { PlayerDataTypes.Step }
): (StoreTypes.Outcome, { unknown })
    local results: { unknown } = {}
    local first = steps[1]
    if first == nil then
        return { ok = true, value = results }, results
    end
    for _, step in steps do
        if step.id ~= first.id then
            return refuse("SeveralRecords"), results
        end
    end
    local session = context.held[first.id]
    if session == nil then
        return refuse("NotLoaded"), results
    elseif session.state ~= "Held" then
        return refuse("Releasing"), results
    end

    local working: { [string]: unknown } = {}
    local changes: { StoreTypes.Change } = {}
    local applied: { PlayerDataTypes.Applied } = {}
    local net: { [string]: number } = {}
    local arrived: { [string]: boolean } = {}
    local left: { [string]: boolean } = {}
    for index, step in steps do
        local operation = context.operations[step.operation]
        if operation == nil then
            error(`the operation "{step.operation}" is not declared on this instance`, 0)
        end
        local entry = context.slices.slices[operation.slice]
        local old = working[operation.slice]
        if old == nil then
            old = session.data[operation.slice]
        end
        local outcome = runOperation(operation, entry, old, step.args)
        if not outcome.applied then
            return refuse("Refused", outcome.result), results
        end
        local reason, detail = checkSlice(entry, outcome.data)
        if reason ~= nil then
            return refuse(reason, detail), results
        end
        working[operation.slice] = outcome.data
        results[index] = outcome.result
        table.insert(changes, { slice = operation.slice, old = old, new = outcome.data, operation = operation.name })
        for name, difference in outcome.deltas do
            net[name] = (net[name] or 0) + difference
        end
        for _, unique in outcome.uniquesIn do
            arrived[unique] = true
        end
        for _, unique in outcome.uniquesOut do
            left[unique] = true
        end
        local once = operation.once
        table.insert(applied, {
            id = session.id,
            operation = operation.name,
            category = operation.category,
            slice = operation.slice,
            deltas = outcome.deltas,
            uniquesIn = outcome.uniquesIn,
            uniquesOut = outcome.uniquesOut,
            once = if once then once(step.args) else nil,
        })
    end

    local gone: { string } = {}
    for unique in left do
        if not arrived[unique] then
            table.insert(gone, unique)
        end
    end
    if classifyFlow(net, gone) and not exitsOpen(context, session) then
        return refuse(if context.closing then "Closing" else "Frozen"), results
    end
    for _, change in changes do
        commitSlice(context, session, change.slice, change.new, change.old, change.operation)
    end
    for _, event in applied do
        context.signals.applied.fire(event)
    end
    return { ok = true, value = results }, results
end

return applyAll
