-- Asks for the save that makes the new intents of a record durable (design 34.5, step 2), in a
-- thread of its own, one at a time per session: a burst of intents costs one write. It saves
-- again while an intent of the record is still not queued, which happens when it came after the
-- snapshot; a save that is not `Saved` ends the request, and the core's own saves carry the
-- intents later.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedTypes = require("./SharedTypes")
local readZone = require("./readZone")

local function unsent(state: SharedTypes.State, session: PlayerDataTypes.Session): boolean
    local zone = readZone(state.host.zone(session, state.zone))
    local queued = state.queued[session.sessionId] or {}
    if zone == nil then
        return false
    end
    for seq, intent in zone.intents do
        if not queued[seq] and state.declared[intent.operation] ~= nil then
            return true
        end
    end
    return false
end

local function askSave(state: SharedTypes.State, session: PlayerDataTypes.Session)
    local id = session.sessionId
    if state.saving[id] then
        return
    end
    state.saving[id] = true
    local host = state.host
    host.services.tasks.spawn(function()
        local outcome: PlayerDataTypes.SaveOutcome = "Saved"
        while outcome == "Saved" and host.isHeld(session) and unsent(state, session) do
            outcome = host.save(session)
        end
        state.saving[id] = nil
    end)
end

return askSave
