-- Asks for the save that makes the new outbox entries of a source durable (design 11.3, step 2).
-- Never yields: the save runs in its own thread. One request at a time per source, so a burst of
-- transfers costs one write and not one each (E6): the save takes its snapshot when it leaves,
-- and it is asked again only while an entry is still not in the key, which happens when the
-- entry came after the snapshot. A save that is not `Saved` ends the request: the core retries
-- its saves by itself, and the entries become durable with the one that lands.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local asTable = require("../../libraries/asTable")

local function waiting(state: InboxTypes.State, source: InboxTypes.Source): boolean
    local outbox: { [unknown]: unknown } = asTable(state.host.zone(source.session, InboxFormat.ZONE_OUTBOX)) or {}
    for key in outbox do
        if type(key) == "string" and not source.durable[key] then
            return true
        end
    end
    return false
end

local function requestSave(state: InboxTypes.State, source: InboxTypes.Source)
    if source.saving then
        return
    end
    source.saving = true
    local host = state.host
    host.services.tasks.spawn(function()
        local outcome: PlayerDataTypes.SaveOutcome = "Saved"
        while outcome == "Saved" and host.isHeld(source.session) and waiting(state, source) do
            outcome = host.save(source.session)
        end
        source.saving = false
    end)
end

return requestSave
