-- The calls of an instance for an admin, a test or the right to erasure (requirements A28, X5,
-- design 31.9): reset one record to its defaults, and erase one record for good. Both yield.
--
-- `resetAsync(id)` resets a record this server holds through its session, and saves it: the
-- answer is the outcome of that save. A record held nowhere is taken by a quiet load, reset, and
-- released; one another server holds is refused with "Held", never taken from it.
--
-- `eraseAsync(id)` releases the record here if this server holds it, fences it with the erasure
-- mark of X5 and removes its key (`eraseRecord`): "Held" while another server holds it, "Busy"
-- while value is on its way. It erases that one record: the profile of a player with slots or
-- member records is erased after them (design 31.9).
-- It also removes the quarantine copy of the record.
--
-- `readQuarantineAsync(id)` and `repairCorruptAsync(id, record)` are the repair of a record a load
-- refused as `Corrupt` (I4, design 32.4): read the copy, write a fixed record in place of the
-- corrupt one (`readQuarantine`, `repairCorruptRecord`).
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local eraseRecord = require("../records/eraseRecord")
local loadRefusal = require("../records/loadRefusal")
local loadSession = require("../session/loadSession")
local readQuarantine = require("../records/readQuarantine")
local releaseHere = require("../records/releaseHere")
local resetSession = require("./resetSession")
local repairCorruptRecord = require("../records/repairCorruptRecord")
local subjectOf = require("../naming/subjectOf")

type Id = PlayerDataTypes.Id
type Result<R> = PlayerDataTypes.Result<R>

local function createAdminApi(
    context: SessionTypes.Context,
    saveAsync: (id: Id) -> PlayerDataTypes.SaveOutcome
): StoreTypes.AdminApi
    local function resetAsync(id: Id): Result<PlayerDataTypes.SaveOutcome>
        if context.closing then
            return { ok = false, reason = "Closing" }
        end
        local session = context.held[id]
        if session ~= nil then
            if session.state ~= "Held" then
                return { ok = false, reason = "Releasing" }
            end
            local refused: PlayerDataTypes.Reason? = resetSession(context, session)
            if refused ~= nil then
                return { ok = false, reason = refused }
            end
            return { ok = true, value = saveAsync(id) }
        end
        local wrong: PlayerDataTypes.Reason? = loadRefusal(context, id, "quiet")
        if wrong ~= nil then
            return { ok = false, reason = wrong }
        end
        local taken, reason: PlayerDataTypes.Reason? = loadSession(context, id, nil, "quiet")
        if taken == nil then
            return { ok = false, reason = reason or "Held" }
        end
        local refused: PlayerDataTypes.Reason? = resetSession(context, taken)
        local unreleased: PlayerDataTypes.Reason? = releaseHere(context, taken, "Released")
        if refused ~= nil then
            return { ok = false, reason = refused }
        elseif unreleased ~= nil then
            return { ok = false, reason = unreleased }
        end
        return { ok = true, value = "Saved" }
    end

    local function eraseAsync(id: Id): Result<nil>
        if context.closing then
            return { ok = false, reason = "Closing" }
        end
        local subject = subjectOf(id)
        if subject == nil then
            error(`eraseAsync: {tostring(id)} is not the id of a record`, 0)
        end
        local userId: number? = nil
        if subject.kind == "player" or subject.kind == "slot" or subject.kind == "member" then
            userId = subject.userId
        end
        local stopped: PlayerDataTypes.Reason? = eraseRecord(context, id, userId)
        if stopped ~= nil then
            return { ok = false, reason = stopped }
        end
        context.services.report.count("records.erased", 1)
        return { ok = true, value = nil }
    end

    local function repairCorruptAsync(id: Id, record: unknown): Result<nil>
        if context.closing then
            return { ok = false, reason = "Closing" }
        end
        local refused: PlayerDataTypes.Reason?, detail = repairCorruptRecord(context, id, record)
        if refused ~= nil then
            return { ok = false, reason = refused, detail = detail }
        end
        return { ok = true, value = nil }
    end

    return {
        resetAsync = resetAsync,
        eraseAsync = eraseAsync,
        readQuarantineAsync = function(id: Id): Result<PlayerDataTypes.QuarantineCopy?>
            return readQuarantine(context, id)
        end,
        repairCorruptAsync = repairCorruptAsync,
    }
end

return createAdminApi
