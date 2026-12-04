-- What a load refused as `Corrupt` does before it answers (I4, design 32.4): the raw value it read
-- goes to the quarantine key of the record (`nameQuarantine`), then `signals.corrupt` fires with
-- what is wrong and whether the raw value is in quarantine now (copied by this load, or kept from
-- an earlier one), so a game's monitoring knows an operator can read it. Yields.
--
-- The copy is one conditional write that writes only to an absent key: the first copy of a record
-- stays, and a load tried again, on this server or another, writes nothing more. The record's own
-- key is never written: the load that refuses it takes no lock and writes nothing (S3), and the
-- newest corrupt value is always the one the key still holds. Best effort: a copy that fails is
-- counted, and the load answers `Corrupt` all the same, since nothing touched the key. A key that
-- held nothing (a fresh record a validator refuses) has nothing to copy. Each refusal is one
-- `Corrupt` problem (X8), whose detail says what is wrong and where the raw value is.
local KuraTypes = require("../../KuraTypes")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local nameQuarantine = require("../naming/nameQuarantine")
local reportProblem = require("../report/reportProblem")
local safeCall = require("../../libraries/safeCall")
local storableBytes = require("../../libraries/storableBytes")

local function quarantineRecord(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    read: SessionTypes.Read,
    detail: string
): SessionTypes.QuarantineOutcome
    local services = context.services
    services.report.count("records.corrupt", 1)
    local outcome: SessionTypes.QuarantineOutcome = "Empty"
    -- Why the copy is not in quarantine, when it is not.
    local missed: string? = nil
    if read.value ~= nil then
        local failure, name = safeCall(nameQuarantine, context.naming, session.id, services.server.isStudio)
        if failure ~= nil or name == nil then
            missed = `the quarantine has no name: {failure and failure.message}`
            outcome = "Failed"
        else
            local info = read.info
            local copy: KuraTypes.QuarantineCopy = {
                store = session.name.store,
                key = session.name.key,
                -- A string that is not UTF-8 (which `JSONDecode` can read) is kept as a buffer of
                -- its bytes, so the copy is a value the service stores.
                raw = storableBytes(read.value),
                detail = detail,
                version = if info ~= nil then info.Version else nil,
                updatedTime = if info ~= nil then info.UpdatedTime else nil,
                at = services.clocks.time(),
                server = services.server.jobId,
            }
            local seen: { outcome: SessionTypes.QuarantineOutcome? } = { outcome = nil }
            local store = services.dataStores.get(name.store)
            context.budget.spend()
            local answer = callWithin(
                services.tasks.spawn,
                services.tasks.delay,
                services.tasks.resume,
                SessionFormat.CALL_TIMEOUT_SECONDS,
                function(): boolean
                    store:UpdateAsync(name.key, function(stored, keyInfo)
                        if stored ~= nil then
                            seen.outcome = "Kept"
                            return nil, nil, nil
                        end
                        seen.outcome = "Written"
                        -- The user id goes with the copy, so Roblox's erasure tools find it (N6).
                        local userIds, metadata = carryKeyInfo(keyInfo, session.userId)
                        return copy, userIds, metadata
                    end)
                    return true
                end
            )
            outcome = if answer.status == "returned" and seen.outcome ~= nil then seen.outcome else "Failed"
            if outcome == "Written" then
                services.report.count("records.quarantined", 1)
            elseif outcome == "Failed" then
                services.report.count("records.quarantineFailed", 1)
                missed = missed or "the quarantine copy was not written: the raw value stays in its key"
            end
        end
    end
    local kept = outcome == "Written" or outcome == "Kept"
    local copy = if kept
        then "a copy is in quarantine (readQuarantineAsync)"
        elseif missed ~= nil then missed
        else "the key held nothing to copy"
    reportProblem(context, "Corrupt", session.id, `the load is refused (Corrupt): {detail}; {copy}`, nil, nil)
    context.signals.corrupt.fire(session.id, detail, kept)
    return outcome
end

return quarantineRecord
