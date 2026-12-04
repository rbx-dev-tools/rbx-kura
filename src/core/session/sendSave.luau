-- Sends write 2 of a session and says what became of it (design 6.2, 8): `Failed` cannot have
-- landed, `Unknown` may have. Yields until the call answers or `seconds` passed.
--
-- The record is measured in the transform, on the size the service computes, and one that would
-- reach the limit of a key is not sent (requirement E7, `recordBytes`). A cancel that would end
-- the session is first confirmed on a fresh read, because the transform may have been given a
-- cached value (design 6.5): when the fresh read disagrees, nothing was written and the save
-- counts as failed, to be tried again. A throttle code is told to the budget (E3).
local BudgetTypes = require("../budget/BudgetTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("./SessionTypes")
local SliceFormat = require("../slices/SliceFormat")
local SliceTypes = require("../slices/SliceTypes")
local callWithin = require("../../libraries/callWithin")
local carryKeyInfo = require("../record/carryKeyInfo")
local classifyError = require("./classifyError")
local classifyThrottle = require("../budget/classifyThrottle")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local foldClock = require("../record/foldClock")
local readFresh = require("./readFresh")
local readKeyFacts = require("../record/readKeyFacts")
local recordBytes = require("../record/recordBytes")
local saveTransform = require("./saveTransform")
local tellCall = require("../health/tellCall")
local watchRecordSize = require("./watchRecordSize")
local writeRecord = require("../record/writeRecord")

type Sent = SessionTypes.Sent

local function sendSave(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    input: SessionTypes.SaveInput,
    forms: { [string]: SliceTypes.StoredForm },
    seconds: number
): Sent
    local services = context.services
    local last: { seen: SessionTypes.SaveSeen?, bytes: number?, tooLarge: boolean, info: ServiceTypes.KeyInfo? } =
        { tooLarge = false }
    local encodeJson = if services.json then services.json.encode else nil
    context.budget.spend()
    local function call(): boolean
        local value, keyInfo = session.store:UpdateAsync(session.name.key, function(stored, info)
            local record, seen = saveTransform(input, foldClock(stored, info))
            last.seen = seen
            if record == nil then
                return nil, nil, nil
            end
            -- The whole record against the limit of a key, on the size the service computes (E7):
            -- one too large is not sent, since the service would refuse it.
            local written = writeRecord(record)
            local bytes = recordBytes(written, forms, encodeJson)
            last.bytes = bytes
            last.tooLarge = bytes >= SliceFormat.VALUE_LIMIT_BYTES
            if last.tooLarge then
                return nil, nil, nil
            end
            local userIds, metadata = carryKeyInfo(info, session.userId)
            return written, userIds, metadata
        end)
        last.info = keyInfo
        return value ~= nil
    end
    local answer = callWithin(services.tasks.spawn, services.tasks.delay, services.tasks.resume, seconds, call)
    tellCall(context, answer)
    if answer.status == "raised" then
        local throttle: BudgetTypes.ThrottleLevel? = classifyThrottle(answer.failure.message)
        if throttle ~= nil then
            context.budget.throttled(throttle)
        end
        return {
            seen = nil,
            committed = false,
            outcome = classifyError(answer.failure.message),
            throttle = throttle,
            why = `the data store call raised: {answer.failure.message}`,
        }
    elseif answer.status == "timeout" then
        return {
            seen = nil,
            committed = false,
            outcome = "Unknown",
            why = `no answer within {math.ceil(seconds)} seconds`,
        }
    elseif answer.status ~= "returned" then
        return exhaustiveMatch(answer.status)
    end
    local seen = last.seen
    if seen == nil then
        -- A transform that throws cancels silently: nothing was written.
        return {
            seen = nil,
            committed = false,
            outcome = "Failed",
            why = "the save was cancelled: its transform did not run to its end",
        }
    end
    if last.tooLarge then
        services.report.count("record.tooLarge", 1)
        return {
            seen = nil,
            committed = false,
            outcome = "Failed",
            why = `the save was not sent: its record takes {last.bytes or 0} bytes, and a key holds `
                .. `{SliceFormat.VALUE_LIMIT_BYTES - 1}`,
        }
    end
    if answer.value then
        watchRecordSize(context, session, last.bytes or 0)
        -- The stamps of this write, on the service's clock (A31).
        session.keyFacts = readKeyFacts(last.info) or session.keyFacts
    end
    if answer.value or seen.outcome == "Saved" then
        return { seen = seen, committed = answer.value, outcome = "Saved" }
    end
    -- The cancel may only be an opinion about the cache: the same function on a fresh read decides.
    local fresh = readFresh(context, session.name, seconds)
    if fresh == nil then
        return {
            seen = nil,
            committed = false,
            outcome = "Failed",
            why = "the read that confirms a refused write failed",
        }
    end
    local record, confirmed = saveTransform(input, fresh.value)
    if record == nil and confirmed.outcome == "NotOwned" then
        if confirmed.lost then
            services.report.count("write.lost", 1)
        end
        return { seen = confirmed, committed = false, outcome = "NotOwned" }
    end
    return {
        seen = nil,
        committed = false,
        outcome = "Failed",
        why = "the write was cancelled on a cached value and wrote nothing",
    }
end

return sendSave
