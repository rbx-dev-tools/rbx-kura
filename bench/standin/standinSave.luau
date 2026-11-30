-- One save of the stand-in, or the save that releases. Yields. One at a time per session; the
-- snapshot is taken when the call leaves. The four outcomes are those of design 8.1, with every
-- call that raises counted as `Unknown`, and a cancel confirmed on a fresh read before the
-- session ends (design 6.5). The plug-ins hear every save that ended.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local StandinFormat = require("./StandinFormat")
local StandinTypes = require("./StandinTypes")
local carryKeyInfo = require("../../src/core/record/carryKeyInfo")
local stampWritten = require("../../src/core/record/stampWritten")
local standinAnnounce = require("./standinAnnounce")
local standinLeave = require("./standinLeave")
local standinSaveTransform = require("./standinSaveTransform")
local tryCall = require("../../src/modules/inbox/tryCall")
local writeRecord = require("../../src/core/record/writeRecord")

local function standinSave(
    context: StandinTypes.Context,
    memory: StandinTypes.Memory,
    releasing: boolean
): InboxTypes.SaveOutcome
    local services = context.services
    while memory.saving do
        services.tasks.wait(StandinFormat.LANE_POLL_SECONDS)
    end
    if memory.state == "Ended" then
        return "NotOwned"
    end
    memory.saving = true
    memory.revision += 1
    if releasing then
        memory.state = "Releasing"
        memory.releaseRevisions[memory.revision] = true
    end
    local save: InboxTypes.SaveContext = { memory = table.clone(memory.zones), releasing = releasing }
    local snapshot: standinSaveTransform.Snapshot = {
        revision = memory.revision,
        releasing = releasing,
        data = table.clone(memory.data),
        save = save,
        written = stampWritten(services),
    }
    local leaseStart = services.clocks.clock()
    local userId: number? = if type(memory.id) == "number" then memory.id else nil

    local ran, saved = false, false
    local seen: { [string]: unknown } = {}
    local store = services.dataStores.get(memory.place.store)
    local function transform(
        value: unknown,
        info: ServiceTypes.KeyInfo?
    ): (unknown, { number }?, { [string]: unknown }?)
        local record, holds, zones = standinSaveTransform(context, memory, snapshot, value)
        ran, saved, seen = true, holds, zones
        if record == nil then
            return nil, nil, nil
        end
        local userIds, metadata = carryKeyInfo(info, userId)
        return writeRecord(record), userIds, metadata
    end
    local raised = tryCall(function()
        store:UpdateAsync(memory.place.key, transform)
    end)

    local outcome: InboxTypes.SaveOutcome = "Unknown"
    if raised == nil and saved then
        outcome = "Saved"
    elseif raised == nil then
        -- A cancel is an opinion about the cache: the same function decides on a fresh read.
        outcome = "Failed"
        tryCall(function()
            local fresh = services.dataStores.getFresh(memory.place.store, memory.place.key)
            local _, holds = standinSaveTransform(context, memory, snapshot, fresh)
            if ran and not holds then
                outcome = "NotOwned"
            end
        end)
    end

    memory.saving = false
    if outcome ~= "Saved" then
        services.report.count("standin.save." .. outcome, 1)
    end
    memory.lastOutcome = outcome
    if outcome == "Saved" then
        memory.leaseStart = leaseStart
        memory.failures = 0
    else
        memory.failures += 1
    end
    -- Out of the tables before the plug-ins hear the save: the session is no longer held.
    local ended = (outcome == "NotOwned" or (outcome == "Saved" and releasing)) and standinLeave(context, memory)
    for _, plugin in context.plugins do
        local afterSave = plugin.afterSave
        if afterSave ~= nil then
            afterSave(memory.session, outcome, seen, save)
        end
    end
    if ended then
        standinAnnounce(context, memory)
    end
    return outcome
end

return standinSave
