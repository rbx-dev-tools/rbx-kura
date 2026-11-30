-- Step 0 of a transaction (design 11.4): everything that can be refused with nothing written.
-- Never yields. Every participant must be a record this server holds, with its exits open, with
-- no other transaction, and its steps must be accepted on its memory as it is now. The steps are
-- run as a trial: memory is not changed, the current state stays beside the future one until the
-- decision. On success the slices the steps touch are reserved, and the coordinator starts in a
-- thread of its own.
local TransactionFormat = require("./TransactionFormat")
local TransactionTypes = require("./TransactionTypes")
local createPending = require("./createPending")
local groupSteps = require("./groupSteps")
local readZone = require("./readZone")
local runTransaction = require("./runTransaction")

local function startTransaction(
    state: TransactionTypes.State,
    steps: { TransactionTypes.Step }
): TransactionTypes.Pending<nil>
    local host = state.host
    local services = host.services
    state.started += 1
    local id = `{services.server.jobId}{TransactionFormat.ID_SEPARATOR}{string.format("%d", state.started)}`
    local control = createPending(id, state.raise)

    local function refuse(reason: string, detail: unknown?): TransactionTypes.Pending<nil>
        services.report.count("transactions.refused", 1)
        control.settle("failed", { ok = false, reason = reason, detail = detail })
        return control.pending
    end

    local closing, allow = host.closing, host.allow
    if closing ~= nil and closing() then
        return refuse("Closing")
    end
    local grouped = groupSteps(host.recordOf, steps)
    if #grouped.participants == 0 or #grouped.participants > state.limits.maxParticipants then
        return refuse("Invalid")
    end
    local sessions: { TransactionTypes.Session } = {}
    local slices: { { string } } = {}
    for index, record in grouped.participants do
        local session = host.sessionOf(record)
        if session == nil then
            return refuse("NotLoaded", record)
        end
        local closed = if allow ~= nil then allow(session, state.limits.channel) else nil
        if closed ~= nil then
            return refuse(closed, record)
        elseif not host.exitsOpen(session) then
            return refuse("Frozen", record)
        elseif
            state.holds[session.sessionId] ~= nil
            or readZone(host.zone(session, TransactionFormat.ZONE)).pending ~= nil
        then
            -- One transaction at a time per record.
            return refuse("Busy", record)
        end
        local tried = host.steps(session, grouped.steps[record], false, nil)
        if not tried.ok then
            return refuse(tried.reason or "Refused", tried.detail)
        end
        sessions[index] = session
        slices[index] = tried.slices
    end

    local run: TransactionTypes.Run = {
        id = id,
        participants = grouped.participants,
        holds = {},
        control = control,
        reported = false,
        finished = false,
    }
    local at = services.clocks.time()
    for index, record in grouped.participants do
        local session = sessions[index]
        local hold: TransactionTypes.Hold = {
            session = session,
            prepared = {
                id = id,
                participants = grouped.participants,
                steps = grouped.steps[record],
                slices = slices[index],
                by = services.server.jobId,
                at = at,
            },
            sent = false,
            applying = false,
            asked = false,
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
