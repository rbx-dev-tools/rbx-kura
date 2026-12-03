-- The deposit of an entry is confirmed (design 11.3, step 5): the entry leaves the outbox in
-- memory, the next save makes that durable, and its `Pending` settles as done. Never yields.
-- When the session ended meanwhile the entry stays in the key: the next owner's deposit answers
-- "already applied" and acknowledges it then.
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local entryKey = require("./entryKey")
local asTable = Kura.internal.asTable

local function acknowledge(state: InboxTypes.State, source: InboxTypes.Source, entry: InboxTypes.Delivery)
    local host = state.host
    local key = entryKey(entry.to, entry.seq)
    if host.isHeld(source.session) then
        local outbox: { [unknown]: unknown } = {}
        local stored: { [unknown]: unknown } = asTable(host.zone(source.session, InboxFormat.ZONE_OUTBOX)) or {}
        for storedKey, value in stored do
            if storedKey ~= key then
                outbox[storedKey] = value
            end
        end
        host.setZone(source.session, InboxFormat.ZONE_OUTBOX, outbox)
    end
    source.durable[key] = nil
    source.unsent[key] = nil
    source.attempts[entry.to] = nil
    source.retryAt[entry.to] = nil
    local control = source.pendings[key]
    if control ~= nil then
        source.pendings[key] = nil
        control.settle("done", { ok = true, value = nil })
    end
end

return acknowledge
