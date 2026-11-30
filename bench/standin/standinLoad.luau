-- The load loop of the stand-in: write 1 until the record is acquired, a holder that stays still
-- for the lease plus its margin is taken over, or the load times out. Yields. The memory of the
-- session starts as the record the key held: its data, with the defaults of the declared slices,
-- and every zone. The plug-ins then resolve the load, and the periodic save starts.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local StandinFormat = require("./StandinFormat")
local StandinTypes = require("./StandinTypes")
local carryKeyInfo = require("../../src/core/record/carryKeyInfo")
local deepFreeze = require("../../src/libraries/deepFreeze")
local nextBackoff = require("../../src/libraries/nextBackoff")
local stampWritten = require("../../src/core/record/stampWritten")
local standinAcquire = require("./standinAcquire")
local standinEnd = require("./standinEnd")
local standinRelease = require("./standinRelease")
local standinSave = require("./standinSave")
local tryCall = require("../../src/modules/inbox/tryCall")
local writeRecord = require("../../src/core/record/writeRecord")

local function keepSaved(context: StandinTypes.Context, memory: StandinTypes.Memory)
    local services = context.services
    while memory.state == "Held" do
        local wait: number = StandinFormat.RENEW_PERIOD_SECONDS
        if memory.failures > 0 then
            wait = nextBackoff(StandinFormat.SAVE_RETRY_SECONDS, wait, memory.failures, 0.25, services.random.next())
        end
        services.tasks.wait(wait)
        if memory.state == "Held" then
            standinSave(context, memory, false)
        end
    end
end

local function standinLoad(
    context: StandinTypes.Context,
    id: InboxTypes.Id,
    record: string,
    place: InboxTypes.Place
): InboxTypes.Session?
    local services = context.services
    local previous = context.byRecord[record]
    if previous ~= nil then
        standinRelease(context, previous)
    end
    context.loads += 1
    local sessionId = `{services.server.jobId}#{context.loads}`
    local userId: number? = if type(id) == "number" then id else nil
    local store = services.dataStores.get(place.store)
    local started = services.clocks.clock()
    local observed: standinAcquire.Holder? = nil
    local observedAt = started
    -- What the last run of the last transform saw. Plain locals: the transform sets them.
    local outcome: string = "Waiting"
    local acquired: RecordTypes.Record? = nil
    local adopted = false
    local holder: standinAcquire.Holder? = nil
    local leaseStart = started

    while outcome ~= "Acquired" do
        local now = services.clocks.clock()
        if now - started >= StandinFormat.LOAD_TIMEOUT_SECONDS then
            return nil
        end
        local due = observed ~= nil and now - observedAt >= StandinFormat.TAKEOVER_SECONDS

        local written = stampWritten(services)
        leaseStart = now
        holder = nil
        local raised = tryCall(function()
            store:UpdateAsync(
                place.key,
                function(value: unknown, info: ServiceTypes.KeyInfo?): (unknown, { number }?, { [string]: unknown }?)
                    local taken, saw = standinAcquire(sessionId, observed, due, written, value)
                    outcome, acquired, adopted, holder = saw.outcome, saw.record, saw.adopted, saw.holder
                    if taken == nil then
                        return nil, nil, nil
                    end
                    local userIds, metadata = carryKeyInfo(info, userId)
                    return writeRecord(taken), userIds, metadata
                end
            )
        end)
        if raised ~= nil then
            -- It may have landed: the next try finds this session as the owner and adopts it.
            outcome = "Waiting"
        elseif outcome == "Refused" then
            return nil
        end
        local watched = holder
        if watched ~= nil then
            local same = observed ~= nil
                and observed.sessionId == watched.sessionId
                and observed.epoch == watched.epoch
                and observed.renewCount == watched.renewCount
            if not same then
                observed, observedAt = watched, services.clocks.clock()
            end
        end
        if outcome ~= "Acquired" then
            services.tasks.wait(StandinFormat.LOAD_POLL_SECONDS)
        end
    end

    if observed ~= nil then
        -- The record had a holder when this load began: released meanwhile, or taken over.
        services.report.count("standin.loadWaited", 1)
    end
    if acquired == nil then
        return nil
    end
    local data: { [string]: unknown } = {}
    for key, slice in context.slices do
        local value = acquired.data[key]
        if value == nil then
            value = slice.default
        end
        deepFreeze(value)
        data[key] = value
    end
    local session: InboxTypes.Session = { sessionId = sessionId, record = record }
    local memory: StandinTypes.Memory = {
        session = session,
        id = id,
        place = place,
        epoch = acquired.meta.owner.epoch,
        revision = 0,
        releaseRevisions = {},
        state = "Loading",
        data = data,
        zones = table.clone(acquired.zones),
        -- An adopted acquisition has no lease until its first saved write (design 7.3).
        lastOutcome = if adopted then nil else "Saved",
        leaseStart = leaseStart,
        saving = false,
        failures = 0,
    }
    context.sessions[sessionId] = memory
    context.byRecord[record] = memory
    for _, plugin in context.plugins do
        local resolve = plugin.resolveOnLoad
        if resolve ~= nil and not resolve(session, acquired.zones) then
            standinRelease(context, memory)
            standinEnd(context, memory)
            return nil
        end
    end
    memory.state = "Held"
    services.tasks.spawn(function()
        keepSaved(context, memory)
    end)
    return session
end

return standinLoad
