-- What a game may know of the saves of a record this server holds (requirement A32, design
-- 32.3): when its last save landed, what the last one answered, whether a change waits for a
-- save, and the size its last confirmed save measured. Nil when no session is held. Read only:
-- a frozen copy, and nothing is asked of the service.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("./SessionTypes")
local deepFreeze = require("../../libraries/deepFreeze")

local function saveInfoOf(context: SessionTypes.Context, id: PlayerDataTypes.Id): PlayerDataTypes.SaveInfo?
    local session = context.held[id]
    if session == nil then
        return nil
    end
    -- A slice changed at a revision the last confirmed save did not carry (`keepSlice`).
    local dirty = false
    for _, at in session.changed do
        if at >= session.savedRevision then
            dirty = true
            break
        end
    end
    local info: PlayerDataTypes.SaveInfo = {
        savedAt = session.savedAt,
        outcome = session.lastSaveOutcome,
        dirty = dirty,
        bytes = session.recordBytes,
    }
    deepFreeze(info)
    return info
end

return saveInfoOf
