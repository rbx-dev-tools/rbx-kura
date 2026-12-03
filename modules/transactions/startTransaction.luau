-- Step 0 of a transaction (design 11.4): everything that can be refused with nothing written.
-- Never yields. Every participant must be a record this server holds, value free to move, with
-- no other transaction, and its steps must be accepted on its memory as it is now. The steps are
-- run as a trial: memory is not changed, the current state stays beside the future one until the
-- decision. On success the slices the steps touch are reserved, and the coordinator starts in a
-- thread of its own.
local Kura = require("./roblox_packages/Kura")
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local readZone = require("./readZone")
local routeSteps = require("./routeSteps")
local runTransaction = require("./runTransaction")
local createPending = Kura.internal.createPending

local function startTransaction(state: TransactionTypes.State, steps: { Kura.OperationStep }): Kura.Pending<nil>
    local host = state.host
    local services = host.services
    -- Counted on the write window every instance of this server shares, as the core counts its
    -- loads (`createSession`), never per instance: two instances that share a decision store
    -- would otherwise give two transactions one id, and the second would adopt the decision of the
    -- first (decideTransform keeps the decision a key holds, whoever wrote it). The module reaches
    -- the window through the services of its host, which `createStore` always gives one: the
    -- plug-in surface carries no helper for it.
    local window = services.writes
    assert(window ~= nil, "the services of the host carry no write window: make the host with createStore")
    local started = (window.transactions or 0) + 1
    window.transactions = started
    local id = `{services.server.jobId}{TransactionFormat.ID_SEPARATOR}{string.format("%d", started)}`
    local control = createPending(id, services.tasks.resume, state.raise)

    local function refuse(reason: Kura.Reason, detail: unknown?): Kura.Pending<nil>
        services.report.count("transactions.refused", 1)
        control.settle("failed", { ok = false, reason = reason, detail = detail })
        return control.pending
    end

    if host.closing() then
        return refuse("Closing")
    end
    for _, step in steps do
        local badTarget = host.checkTarget(step.id)
        if badTarget ~= nil then
            return refuse("Invalid", badTarget)
        end
    end
    local routed: TransactionTypes.Routed?, refusal: Kura.Reason?, detail: unknown = routeSteps(state, steps)
    if routed == nil then
        local reason: Kura.Reason = refusal or "Invalid"
        return refuse(reason, detail)
    end
    if #routed.participants == 0 or #routed.participants > state.limits.maxParticipants then
        return refuse("Invalid")
    end
    local sessions: { Kura.Session } = {}
    local slices: { { string } } = {}
    for index, name in routed.participants do
        local place = routed.places[name]
        local placeHost = place.member.host
        if placeHost.closing() then
            -- Another instance of the group began to close (design 36.8).
            return refuse("Closing")
        end
        local session = placeHost.sessionOf(place.record)
        if session == nil then
            return refuse("NotLoaded", name)
        end
        local stored = readZone(placeHost.zone(session, TransactionFormat.ZONE))
        if not placeHost.canMoveValue(session) then
            return refuse("NotConfirmed", name)
        elseif state.holds[session.sessionId] ~= nil or stored.pending ~= nil or stored.foreign ~= nil then
            -- One transaction at a time per record.
            return refuse("Busy", name)
        end
        local tried = placeHost.steps(session, routed.steps[name], "trial", nil)
        if not tried.ok then
            local why: Kura.Reason = tried.reason or "Refused"
            return refuse(why, tried.detail)
        end
        sessions[index] = session
        slices[index] = tried.slices
    end

    local run: TransactionTypes.Run = {
        id = id,
        participants = routed.participants,
        holds = {},
        control = control,
        reported = false,
        finished = false,
    }
    local at = services.clocks.time()
    for index, name in routed.participants do
        local session = sessions[index]
        local hold: TransactionTypes.Hold = {
            member = routed.places[name].member,
            name = name,
            session = session,
            prepared = {
                id = id,
                participants = routed.participants,
                steps = routed.steps[name],
                slices = slices[index],
                by = services.server.jobId,
                at = at,
            },
            phase = "reserved",
            run = run,
        }
        table.insert(run.holds, hold)
        state.holds[session.sessionId] = hold
    end
    state.active += 1
    services.report.count("transactions.started", 1)
    services.tasks.spawn(function()
        runTransaction(state, run)
    end)
    return control.pending
end

return startTransaction
