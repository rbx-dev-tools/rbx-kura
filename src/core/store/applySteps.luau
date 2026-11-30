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
-- A slice a plug-in reserves is not changed at all, value or not (`changeRefusal`): the change is
-- refused with the reason of the plug-in ("Busy" for a pending transaction).
--
-- `mode` says what becomes of steps that were accepted (`StoreTypes.StepsMode`): kept, or tried
-- and dropped, or kept as decided, for the steps of a transaction that committed. Decided steps
-- are those of one plug-in, `owner`, on slices it reserves itself: every slice they touch must be
-- reserved by it, or they are refused ("NotReserved"). Its own reservation does not stop them,
-- and no plug-in is asked whether value may leave; the reservation of any other plug-in still
-- refuses them. The lease of the core is asked in every mode.
--
-- Every slice is kept before any listener is told: a listener that changes a slice a later step
-- also changed is not written over, and finds the record as all the steps left it.
--
-- `counterpart` is the other record of a transfer, when a module applies the steps: it goes to
-- the listeners of `applied` with the session, the record and the totals after each step.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local changeRefusal = require("../session/changeRefusal")
local checkSlice = require("../slices/checkSlice")
local classifyFlow = require("../operations/classifyFlow")
local exitRefusal = require("../session/exitRefusal")
local keepSlice = require("./keepSlice")
local leaseRefusal = require("../session/leaseRefusal")
local reservationOf = require("../session/reservationOf")
local runOperation = require("../operations/runOperation")
local tellChanged = require("./tellChanged")

local function refuse(reason: string, detail: unknown?): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = detail, value = nil }
end

local function applySteps(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    steps: { PlayerDataTypes.Step },
    counterpart: string?,
    mode: StoreTypes.StepsMode,
    owner: PlayerDataTypes.Plugin?
): (StoreTypes.Outcome, { unknown }, { PlayerDataTypes.Applied })
    local results: { unknown } = {}
    local applied: { PlayerDataTypes.Applied } = {}
    if session.state == "Ended" or session.state == "Loading" then
        return refuse("NotLoaded"), results, applied
    elseif session.state ~= "Held" then
        return refuse("Releasing"), results, applied
    end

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
        local entry = context.slices.slices[operation.slice]
        local old = working[operation.slice]
        if old == nil then
            old = session.data[operation.slice]
        end
        local outcome = runOperation(operation, entry, old, step.args)
        if not outcome.applied then
            return refuse("Refused", outcome.result), results, applied
        end
        local reason, detail = checkSlice(entry, outcome.data)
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
    -- Only decided steps are made for a plug-in, and only on what that plug-in reserves.
    local reserver: PlayerDataTypes.Plugin? = if mode == "decided" then owner else nil
    for _, change in changes do
        if
            mode == "decided" and (reserver == nil or reservationOf(context, session, reserver, change.slice) == nil)
        then
            return refuse("NotReserved", change.slice), results, applied
        end
        local reserved = changeRefusal(context, session, change.slice, reserver)
        if reserved ~= nil then
            return refuse(reserved), results, applied
        end
    end
    if classifyFlow(net, gone) then
        local closed = leaseRefusal(context, session)
        if mode ~= "decided" then
            closed = closed or exitRefusal(context, session, nil)
            for _, change in changes do
                closed = closed or exitRefusal(context, session, change.slice)
            end
        end
        if closed ~= nil then
            return refuse(closed), results, applied
        end
    end
    if mode == "trial" then
        return { ok = true, value = results }, results, applied
    end
    for _, change in changes do
        keepSlice(context, session, change.slice, change.new)
    end
    for _, change in changes do
        tellChanged(context, session, change.slice, change.new, change.old, change.operation)
    end
    for _, event in events do
        context.signals.applied.fire(event)
    end
    return { ok = true, value = results }, results, events
end

return applySteps
