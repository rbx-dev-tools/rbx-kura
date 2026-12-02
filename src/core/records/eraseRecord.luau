-- Erases one record for good (N8, X5, design 29.3, 31.9): the steps a deletion of a slot shares
-- with the erasure of any record. Yields. Nil once the key is gone, or the reason it stops:
--
--   1. The record is released here if this server holds it ("Busy" when value is on its way).
--   2. It is fenced: the erasure mark of X5 is written in one conditional write (`fenceRecord`),
--      so a session elsewhere that still believes it holds the record gets `NotOwned` at its next
--      save. A record another server holds is taken first by a quiet load, which waits until its
--      holder is gone and never takes it from a live one ("Held").
--   3. The key is removed.
--   4. The quarantine copy of the record, if any, is removed (I4, design 32.4).
--
-- `userId` is the player the key belongs to, carried in its key info until it is removed.
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local deletionBlocked = require("./deletionBlocked")
local fenceRecord = require("./fenceRecord")
local loadSession = require("../session/loadSession")
local nameQuarantine = require("../naming/nameQuarantine")
local nameRecord = require("../naming/nameRecord")
local releaseHere = require("./releaseHere")
local removeKey = require("./removeKey")
local safeCall = require("../../libraries/safeCall")

local function eraseRecord(
    context: SessionTypes.Context,
    id: PlayerDataTypes.Id,
    userId: number?
): PlayerDataTypes.Reason?
    local name = nameRecord(context.naming, id, context.services.server.isStudio)
    local here = context.sessions[name.store .. "/" .. name.key]
    if here ~= nil and here.state == "Held" and deletionBlocked(context, here) then
        return "Busy"
    end
    local unreleased: PlayerDataTypes.Reason? = releaseHere(context, here, "Erased")
    if unreleased ~= nil then
        return unreleased
    end
    local fenced: RecordsTypes.Fenced = fenceRecord(context, name, userId)
    if fenced == "Held" then
        -- Another server holds it, or did and stopped: a quiet load takes it once its holder is
        -- gone, and gives it back at once.
        local taken: SessionTypes.Session?, reason: PlayerDataTypes.Reason? = loadSession(context, id, nil, "quiet")
        if taken ~= nil then
            local blocked = deletionBlocked(context, taken)
            unreleased = releaseHere(context, taken, "Erased")
            if blocked then
                return "Busy"
            elseif unreleased ~= nil then
                return unreleased
            end
            fenced = fenceRecord(context, name, userId)
        elseif reason == "Erased" then
            -- Fenced meanwhile, by an earlier try: the key is left to remove.
            fenced = "Fenced"
        else
            return reason or "Held"
        end
    end
    if fenced == "Held" then
        return "Held"
    elseif fenced == "Busy" then
        return "Busy"
    elseif fenced == "Failed" then
        return "SaveFailed"
    elseif fenced == "Fenced" and not removeKey(context, name) then
        return "SaveFailed"
    end
    -- The copy a corrupt load left in quarantine goes too (I4): it holds the same player's data.
    -- A record whose copy would have a key over the limit never had one (`quarantineRecord`).
    local unnamed, quarantine = safeCall(nameQuarantine, context.naming, id, context.services.server.isStudio)
    if unnamed == nil and quarantine ~= nil and not removeKey(context, quarantine) then
        return "SaveFailed"
    end
    return nil
end

return eraseRecord
