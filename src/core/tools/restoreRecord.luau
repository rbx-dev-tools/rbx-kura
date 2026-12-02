-- Restores one record to the version its key held at a time (requirement X2, design 32.8), through
-- the session protocol: never a write outside a session (P1). Yields.
--
--   1. The key as it is now, read fresh. A key that holds nothing is refused with "Erased" unless
--      the operator states the player was not erased (`notErased`): Roblox's automatic erasure
--      leaves no mark (X5), and an erasure removes the key after its mark, so a time after the
--      removal finds nothing either. A key that holds the mark is refused by the decode or the load.
--   2. The version current at `atMs`. When the key was not written after `atMs` (its
--      `UpdatedTime`, on the service's clock, is at or before it), that version is the key as it
--      is now: `GetVersionAtTimeAsync` misses a version for up to a second after its write
--      (section 0), so a restore to a time just after the last write never depends on it.
--      Otherwise it is read with `GetVersionAtTimeAsync`, not found by listing versions. It is
--      decoded as a load decodes a record (`decodeView`): its serializers and migrations bring it
--      to this build. A version that holds the erasure mark is refused with "Erased", one this
--      build cannot read with a load's reason, and a time when the key held nothing with
--      "Invalid".
--   3. A quiet load: a record another server holds is never taken ("Held"), nor one this server
--      holds (the admin releases it first: a restore replaces what a player plays with).
--   4. "Busy" while value is on its way, in a zone of the record: the old data would not show the
--      debit of a transfer whose credit is still to come. A slice a plug-in reserves refuses it
--      with that plug-in's reason (a transaction being decided).
--   5. The old data in every slice (`replaceSlices`), the zones of now kept: the purchase ids,
--      the markers, the index, so a restore grants no purchase or marked grant a second time.
--      The epoch went up with the load. Then the release, whose save is the answer.
local KuraTypes = require("../../KuraTypes")
local NamingTypes = require("../naming/NamingTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("../session/SessionTypes")
local ToolTypes = require("./ToolTypes")
local decodeView = require("../view/decodeView")
local deepCopy = require("../../libraries/deepCopy")
local inFlight = require("../records/inFlight")
local kindOf = require("../naming/kindOf")
local loadRefusal = require("../records/loadRefusal")
local loadSession = require("../session/loadSession")
local nameRecord = require("../naming/nameRecord")
local readKey = require("./readKey")
local releaseHere = require("../records/releaseHere")
local replaceSlices = require("../store/replaceSlices")
local sealOrRefuse = require("../session/sealOrRefuse")

type Result = KuraTypes.Result<KuraTypes.SaveOutcome>

local function refuse(reason: KuraTypes.Reason, detail: string?): Result
    return { ok = false, reason = reason, detail = detail }
end

-- Puts the old data in the session, or says why not.
local function putBack(
    context: SessionTypes.Context,
    session: SessionTypes.Session,
    data: { [string]: unknown }
): KuraTypes.Reason?
    if inFlight(session.zones) then
        return "Busy"
    end
    return replaceSlices(context, session, function(key: string): unknown
        return deepCopy(data[key])
    end)
end

local function restoreRecord(
    context: SessionTypes.Context,
    id: KuraTypes.Id,
    atMs: number,
    options: ToolTypes.RestoreOptions?
): Result
    local kind: NamingTypes.RecordKind? = kindOf(id)
    if kind == nil then
        error(`restoreAsync: {tostring(id)} is not the id of a record`, 0)
    elseif type(atMs) ~= "number" or atMs ~= atMs or atMs < 0 or atMs == math.huge then
        error(`restoreAsync: the time is in milliseconds since the Unix epoch, got {tostring(atMs)}`, 0)
    end
    if context.closing then
        return refuse("Closing", nil)
    elseif context.held[id] ~= nil then
        return refuse("Held", "this server holds the record: release it first")
    elseif sealOrRefuse(context, `the first restore, of {id}`) then
        return refuse("MigrationFailed", "the declarations of the slices cannot work together")
    end
    local wrong: KuraTypes.Reason? = loadRefusal(context, id, "quiet")
    if wrong ~= nil then
        return refuse(wrong, nil)
    end
    local services = context.services
    local dataStores = services.dataStores
    local versionAt = dataStores.versionAt
    if versionAt == nil then
        return refuse("ReadFailed", "this storage keeps no versions")
    end
    local isStudio = services.server.isStudio
    local name = nameRecord(context.naming, id, isStudio)

    local info: ServiceTypes.KeyInfo? = nil
    local current, currentProblem = readKey(context, function(): unknown
        local value, read = dataStores.getFresh(name.store, name.key)
        info = read
        return value
    end)
    if currentProblem ~= nil then
        return refuse("ReadFailed", currentProblem)
    elseif current == nil and not (options ~= nil and options.notErased == true) then
        return refuse("Erased", "the key holds nothing: an automatic erasure leaves no mark, so pass notErased")
    end

    local old: unknown = current
    if current == nil or info == nil or info.UpdatedTime > atMs then
        local version, oldProblem = readKey(context, function(): unknown
            return (versionAt(name.store, name.key, atMs))
        end)
        if oldProblem ~= nil then
            return refuse("ReadFailed", oldProblem)
        end
        old = version
    end
    local decoded = decodeView(context.slices, context.mode, old, isStudio, kind)
    if decoded.kind == "absent" then
        return refuse("Invalid", "the key held nothing at that time")
    elseif decoded.kind == "refused" then
        return refuse(decoded.reason, decoded.detail)
    end
    local data = decoded.data

    local taken, reason: KuraTypes.Reason? = loadSession(context, id, nil, "quiet")
    if taken == nil then
        return refuse(reason or "Held", nil)
    end
    local refused: KuraTypes.Reason? = putBack(context, taken, data)
    local unreleased: KuraTypes.Reason? = releaseHere(context, taken, "Released")
    if refused ~= nil then
        return refuse(refused, nil)
    elseif unreleased ~= nil then
        return refuse(unreleased, nil)
    end
    services.report.count("records.restored", 1)
    return { ok = true, value = "Saved" }
end

return restoreRecord
