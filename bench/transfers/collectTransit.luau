-- The transfers that are on their way in a set of stored records, each once, by
-- "<source>><target>#<seq>". An entry is on its way when it is parked, when it waits in an inbox
-- above `applied`, or when it is in an outbox and its target neither applied it nor holds it. An
-- outbox entry whose target applied it is only waiting for its acknowledgement: it is delivered.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local TransferTypes = require("./TransferTypes")

local function transferId(entry: InboxTypes.Delivery): string
    return `{entry.from}>{entry.to}#{string.format("%d", entry.seq)}`
end

local function collectTransit(stored: { TransferTypes.Stored }): { [string]: TransferTypes.InTransit }
    local byName: { [string]: TransferTypes.Stored } = {}
    for _, one in stored do
        byName[one.name] = one
    end
    local transit: { [string]: TransferTypes.InTransit } = {}
    for _, one in stored do
        for _, entry in one.parked do
            transit[transferId(entry)] = { entry = entry, where = "parked" }
        end
        for _, entry in one.inbox do
            if entry.seq > (one.applied[entry.from] or 0) then
                transit[transferId(entry)] = { entry = entry, where = "inbox" }
            end
        end
    end
    for _, one in stored do
        for _, entry in one.outbox do
            local target = byName[entry.to]
            -- A target that forgot the source counts what is at or below its floor as applied.
            local applied = if target ~= nil then target.applied[entry.from] or target.appliedFloor else 0
            local id = transferId(entry)
            if entry.seq > applied and transit[id] == nil then
                transit[id] = { entry = entry, where = "outbox" }
            end
        end
    end
    return transit
end

return collectTransit
