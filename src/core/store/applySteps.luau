-- Applies named operations to the memory of one session, all or nothing, synchronously
-- (requirements A1, A3, A4). Every step runs on what the steps before it made; nothing is kept
-- until all of them were accepted. Returns the outcome, the results of the steps in order, and
-- what each step moved.
--
-- Whether the change lets value out is measured on the whole: the differences of the totals are
-- added by name and a unique item that leaves one slice for another has not left the record. A
-- change that lowers a total or drops an item needs the exits open, for the record and for each
-- slice it touches, or it is refused with the reason ("Frozen", "Closing", what a plug-in closes
-- them with) and nothing changes.
--
-- `counterpart` is the other record of a transfer, when a module applies the steps: it goes to
-- the listeners of `applied` with the session, the record and the totals after each step.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local askAllow = require("./askAllow")
local checkSlice = require("../slices/checkSlice")
local classifyFlow = require("../operations/classifyFlow")
local commitSlice = require("./commitSlice")
local exitRefusal = require("../session/exitRefusal")
local originOf = require("./originOf")
local runOperation = require("../operations/runOperation")
local safeCall = require("../../libraries/safeCall")

local function refuse(reason: PlayerDataTypes.Reason, detail: unknown?): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = detail, value = nil }
end

local function applySteps(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    steps: { PlayerDataTypes.Step },
    counterpart: string?,
    given: PlayerDataTypes.Origin
): (StoreTypes.Outcome, { unknown }, { PlayerDataTypes.Applied })
    local results: { unknown } = {}
    local applied: { PlayerDataTypes.Applied } = {}
    if session.state == "Ended" or session.state == "Loading" then
        return refuse("NotLoaded"), results, applied
    elseif session.state ~= "Held" then
        return refuse("Releasing"), results, applied
    end

    local origin: PlayerDataTypes.Origin = originOf(context, given)
    local working: { [string]: unknown } = {}
    local changes: { StoreTypes.Change } = {}
    local events: { PlayerDataTypes.Applied } = {}
    local net: { [string]: number } = {}
    local arrived: { [string]: boolean } = {}
    local left: { [string]: boolean } = {}
    for index, step in steps do
        local operation = context.operations[step.operation]
        if operation == nil then
            error(`the operation "{step.operation}" is not declared on this instance`, 0)
        end
        if #context.allowHooks > 0 then
            local refused: PlayerDataTypes.Reason? = askAllow(context, {
                id = session.id,
                record = session.handle.record,
                slice = operation.slice,
                operation = operation.name,
                args = step.args,
                counterpart = counterpart,
                origin = origin,
            })
            if refused ~= nil then
                return refuse(refused), results, applied
            end
        end
        local entry = context.slices.slices[operation.slice]
        local old = working[operation.slice]
        if old == nil then
            old = session.data[operation.slice]
        end
        -- The game's `run`, totals and uniques: what they raise is a refusal with its stack, never
        -- an error thrown through the core.
        local ran = safeCall(runOperation, operation, entry, old, step.args)
        if not ran.ok then
            context.raise(`the operation "{operation.name}" raised: {ran.failure.traceback}`)
            return refuse("Raised", ran.failure), results, applied
        end
        local outcome = ran.value
        if not outcome.applied then
            return refuse("Refused", outcome.result), results, applied
        end
        local reason: PlayerDataTypes.Reason?, detail = checkSlice(entry, outcome.data)
        if reason ~= nil then
            return refuse(reason, detail), results, applied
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
        table.insert(events, {
            id = session.id,
            operation = operation.name,
            category = operation.category,
            slice = operation.slice,
            deltas = outcome.deltas,
            uniquesIn = outcome.uniquesIn,
            uniquesOut = outcome.uniquesOut,
            once = if once then once(step.args) else nil,
            record = session.handle.record,
            session = session.sessionId,
            counterpart = counterpart,
            balances = outcome.balances,
        })
    end

    local gone: { string } = {}
    for unique in left do
        if not arrived[unique] then
            table.insert(gone, unique)
        end
    end
    if classifyFlow(net, gone) then
        local closed: PlayerDataTypes.Reason? = exitRefusal(context, session, nil)
        for _, change in changes do
            if closed ~= nil then
                break
            end
            closed = exitRefusal(context, session, change.slice)
        end
        if closed ~= nil then
            return refuse(closed), results, applied
        end
    end
    for _, change in changes do
        commitSlice(context, session, change.slice, change.new, change.old, change.operation)
    end
    for _, event in events do
        context.signals.applied.fire(event)
    end
    return { ok = true, value = results }, results, events
end

return applySteps
