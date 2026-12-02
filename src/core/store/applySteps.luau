-- Applies steps to the memory of one session, all or nothing, synchronously (requirements A1, A3,
-- A4, A19): named operations, and plain updates of a slice (`planStep`). Every step runs on what
-- the steps before it made; nothing is kept until all of them were accepted. Returns the outcome,
-- the results of the steps in order (an operation's result, an update's new value), and what each
-- operation moved.
--
-- An update step keeps every rule of a plain update: the slice's checks and its freezing, the
-- `allow` hooks asked with no operation, and value that leaves through operations: what the
-- updates lower on the whole raises in Studio and tests and is counted in production
-- (`reportLowered`, A3). It produces no `applied` event, and its edit is logged for the replay
-- check (A11).
--
-- Whether the change lets value out is measured on the whole, updates included: the differences
-- of the amounts are added by valuable name and a unique item that leaves one slice for another
-- has not left the record. A change that lowers an amount or drops an item needs value free to
-- move, for the record and for each slice it touches, or it is refused with the reason
-- ("NotConfirmed", "Closing", what a plug-in blocks it with) and nothing changes.
--
-- A slice a plug-in reserves is not changed at all, value or not (`changeRefusal`): the change is
-- refused with the reason of the plug-in ("Busy" for a pending transaction).
--
-- `mode` says what becomes of steps that were accepted (`StoreTypes.StepsMode`): kept, or tried
-- and dropped, or kept as decided, for the steps of a transaction that committed. Decided steps
-- are those of one plug-in, `owner`, on slices it reserves itself: every slice they touch must be
-- reserved by it, or they are refused ("NotReserved"). Its own reservation does not stop them,
-- and neither a plug-in nor an `allow` hook of the game is asked whether they may run: they
-- complete what a prepare accepted and a write made durable. The reservation of any other plug-in
-- still refuses them. The lease of the core is asked in every mode; decided steps ask only its
-- time (`leaseRunning`), not whether the session releases or the server closes.
--
-- Every slice is kept before any listener is told, and told once whatever the number of steps
-- that changed it: a listener that changes a slice a later step also changed is not written over,
-- and finds the record as all the steps left it.
--
-- `counterpart` is the other record of a transfer, when a module applies the steps: it goes to
-- the listeners of `applied` with the session, the record and the amounts after each step.
local KuraTypes = require("../../KuraTypes")
local MarkerFormat = require("../operations/MarkerFormat")
local OperationTypes = require("../operations/OperationTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local askAllow = require("./askAllow")
local callGame = require("../../libraries/callGame")
local changeRefusal = require("../session/changeRefusal")
local classifyFlow = require("../operations/classifyFlow")
local countMarkers = require("../operations/countMarkers")
local failureVerb = require("../../libraries/failureVerb")
local findEditLowered = require("./findEditLowered")
local keepMarkers = require("../operations/keepMarkers")
local keepSlice = require("./keepSlice")
local kindRefusal = require("../records/kindRefusal")
local leaseRefusal = require("../session/leaseRefusal")
local leaseRunning = require("../session/leaseRunning")
local logReplay = require("./logReplay")
local moveRefusal = require("../session/moveRefusal")
local originOf = require("./originOf")
local planStep = require("./planStep")
local readMarkers = require("../operations/readMarkers")
local recordRefusal = require("../session/recordRefusal")
local refuseStep = require("./refuseStep")
local reportImpure = require("./reportImpure")
local reportLowered = require("./reportLowered")
local reservationOf = require("../session/reservationOf")
local runStep = require("./runStep")
local tellChanged = require("./tellChanged")
local warnSlowCopy = require("./warnSlowCopy")

local function refuse(reason: KuraTypes.Reason, detail: unknown?): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = detail, value = nil }
end

local function applySteps(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    steps: { KuraTypes.Step },
    counterpart: string?,
    given: KuraTypes.Origin,
    mode: StoreTypes.StepsMode,
    owner: KuraTypes.Plugin?
): (StoreTypes.Outcome, { unknown }, { KuraTypes.Applied })
    local results: { unknown } = {}
    local applied: { KuraTypes.Applied } = {}
    local decided: boolean = mode == "decided"
    if session.state == "Ended" or session.state == "Loading" then
        return refuse("NotLoaded"), results, applied
    elseif session.state ~= "Held" and not (decided and session.state == "Releasing") then
        -- A release waits for the decided steps of a reservation (`awaitCollectable`), so that
        -- its write carries them with their outcome. Steps that come after its snapshot left are
        -- in no write, and neither is the outcome a module asks with them: the key keeps the
        -- pending state, for the next owner.
        return refuse("Releasing"), results, applied
    end

    local origin: KuraTypes.Origin = originOf(context, given)
    local working: { [string]: unknown } = {}
    local changes: { StoreTypes.Change } = {}
    local changeOf: { [string]: StoreTypes.Change } = {}
    local events: { KuraTypes.Applied } = {}
    local net: { [string]: number } = {}
    local arrived: { [string]: boolean } = {}
    local left: { [string]: boolean } = {}
    local flows: { StoreTypes.EditFlow } = {}
    local logged: { SessionTypes.ReplayEntry } = {}
    -- The markers the record holds, read at the first step that names one, and those this change
    -- sets (A26).
    local held: { [string]: number }? = nil
    local marked: { [string]: boolean } = {}
    for index, step in steps do
        local planned = planStep(context, step)
        local operation = planned.operation
        local key = planned.slice
        local wrongKind: KuraTypes.Reason? = kindRefusal(context, session, key)
        if wrongKind ~= nil then
            return refuseStep(wrongKind, nil, index, planned, { kind = "rule" }), results, applied
        end
        if #context.allowHooks > 0 and mode ~= "decided" then
            local refused: KuraTypes.Reason? = askAllow(context, {
                id = session.id,
                record = session.handle.record,
                slice = key,
                operation = if operation ~= nil then operation.name else nil,
                args = planned.args,
                counterpart = counterpart,
                origin = origin,
            })
            if refused ~= nil then
                return refuseStep(refused, nil, index, planned, { kind = "rule" }), results, applied
            end
        end
        local entry = planned.entry
        local old = working[key]
        if old == nil then
            old = session.data[key]
        end
        -- The game's `run` or edit, totals, uniques, validator, serializer and `once`, in one coroutine:
        -- what they raise or a yield is a refusal with its stack, never an error thrown through the
        -- core (A12).
        local settings: OperationTypes.WriteSettings =
            { writes = planned.writes, doubleRun = entry.doubleRun, clock = context.services.clocks.clock }
        local once = if operation ~= nil then operation.once else nil
        local marker = if operation ~= nil then operation.marker else nil
        local failure, ran =
            callGame(context.detectYields, runStep, planned.run, once, marker, entry, old, planned.args, settings)
        if failure ~= nil then
            context.raise(`{planned.what} {failureVerb(failure.kind)}: {failure.traceback}`)
            return refuseStep(failure.kind, failure, index, planned, { kind = "failed", failure = failure }),
                results,
                applied
        end
        local outcome = ran.outcome
        local impure = outcome.difference
        if impure ~= nil then
            reportImpure(context, planned.what, impure)
        end
        warnSlowCopy(context, key, outcome.seconds)
        if not outcome.applied then
            local result = outcome.result
            return refuseStep("Refused", result, index, planned, { kind = "refused", result = result }),
                results,
                applied
        end
        local reason: KuraTypes.Reason? = ran.refusal
        if reason ~= nil then
            local message: string = ran.detail or reason
            return refuseStep(reason, ran.detail, index, planned, { kind = "invalid", message = message }),
                results,
                applied
        end
        if outcome.changed then
            local tooLarge: KuraTypes.Reason?, why = recordRefusal(context, session, key, outcome.data, working)
            if tooLarge ~= nil then
                local message: string = why or tooLarge
                return refuseStep(tooLarge, why, index, planned, { kind = "invalid", message = message }),
                    results,
                    applied
            end
        end
        -- A marker the record holds, or one an earlier step of this change sets, refuses the step
        -- (A26). Decided steps complete what a prepare accepted: they set it and refuse nothing.
        local markerName = ran.marker
        if markerName ~= nil then
            local known = held or readMarkers(session.zones[MarkerFormat.ZONE])
            held = known
            if not decided and (marked[markerName] or known[markerName] ~= nil) then
                return refuseStep("Duplicate", markerName, index, planned, { kind = "rule" }), results, applied
            end
            -- The zone is bounded: past `MAX_MARKERS` a new marker is refused, so the grant is
            -- never given without the marker that keeps it from being given twice.
            if not decided and countMarkers(known, marked) >= MarkerFormat.MAX_MARKERS then
                return refuseStep("TooMany", markerName, index, planned, { kind = "rule" }), results, applied
            end
            marked[markerName] = true
        end
        -- An operation answers its result, an update the value it leaves (A19).
        results[index] = if operation ~= nil then outcome.result else outcome.data
        if outcome.changed then
            working[key] = outcome.data
            local name = if operation ~= nil then operation.name else nil
            local stepArgs: unknown = if operation ~= nil then planned.args else nil
            local change = changeOf[key]
            if change == nil then
                change = { slice = key, old = old, new = outcome.data, operation = name, args = stepArgs }
                changeOf[key] = change
                table.insert(changes, change)
            else
                change.new = outcome.data
                change.operation = name
                change.args = stepArgs
            end
            local written: SessionTypes.ReplayEntry? = nil
            if operation ~= nil then
                written = {
                    kind = "operation",
                    slice = key,
                    name = operation.name,
                    run = operation.run,
                    writes = planned.writes,
                    args = planned.args,
                    after = outcome.data,
                }
            elseif step.kind == "update" then
                written =
                    { kind = "edit", slice = key, edit = step.edit, writes = planned.writes, after = outcome.data }
            end
            if written ~= nil then
                table.insert(logged, written)
            end
        end
        for name, difference in outcome.deltas do
            net[name] = (net[name] or 0) + difference
        end
        for _, ids in outcome.uniquesIn do
            for _, unique in ids do
                arrived[unique] = true
            end
        end
        for _, ids in outcome.uniquesOut do
            for _, unique in ids do
                left[unique] = true
            end
        end
        if operation == nil then
            table.insert(flows, { slice = key, deltas = outcome.deltas, uniquesOut = outcome.uniquesOut })
            continue
        end
        table.insert(events, {
            id = session.id,
            operation = operation.name,
            category = operation.category,
            slice = key,
            deltas = outcome.deltas,
            uniquesIn = outcome.uniquesIn,
            uniquesOut = outcome.uniquesOut,
            once = ran.once,
            record = session.handle.record,
            session = session.sessionId,
            counterpart = counterpart,
            origin = origin,
            balances = outcome.balances,
            args = planned.args,
            data = outcome.data,
        })
    end

    -- Value leaves through operations (A3): what the updates lower on the whole raises in Studio
    -- and tests, before anything is kept, and is counted in production.
    local loweredSlice, lowered = findEditLowered(flows, arrived)
    if loweredSlice ~= nil and lowered ~= nil then
        reportLowered(context, loweredSlice, lowered)
    end
    local gone: { string } = {}
    for unique in left do
        if not arrived[unique] then
            table.insert(gone, unique)
        end
    end
    -- Only decided steps are made for a plug-in, and only on what that plug-in reserves.
    local reserver: KuraTypes.Plugin? = if mode == "decided" then owner else nil
    for _, change in changes do
        if
            mode == "decided" and (reserver == nil or reservationOf(context, session, reserver, change.slice) == nil)
        then
            return refuse("NotReserved", change.slice), results, applied
        end
        local reserved: KuraTypes.Reason? = changeRefusal(context, session, change.slice, reserver)
        if reserved ~= nil then
            return refuse(reserved), results, applied
        end
    end
    if classifyFlow(net, gone) then
        -- Decided steps ask the time of the lease and nothing else: a session that releases, or a
        -- server that closes, still puts them in memory, since its release is the last write
        -- that can carry them with their outcome (design 11.4). Nothing lets value out of the
        -- record meanwhile: every other move is refused there.
        local closed: KuraTypes.Reason? = leaseRefusal(context, session)
        if decided then
            local running: KuraTypes.Reason? = if leaseRunning(context, session) then nil else "NotConfirmed"
            closed = running
        else
            if closed == nil then
                closed = moveRefusal(context, session, nil)
            end
            for _, change in changes do
                if closed ~= nil then
                    break
                end
                closed = moveRefusal(context, session, change.slice)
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
    keepMarkers(session.zones, marked, context.services.clocks.time())
    for _, change in changes do
        tellChanged(context, session, change.slice, change.new, change.old, change.operation, change.args)
    end
    for _, written in logged do
        logReplay(context, session, written)
    end
    for _, event in events do
        context.signals.applied.fire(event)
    end
    return { ok = true, value = results }, results, events
end

return applySteps
