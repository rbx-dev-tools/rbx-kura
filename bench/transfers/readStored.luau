-- Every record the player store holds, read from the service itself (no server, no cache), with
-- the zones of the transfers narrowed. A stored value that is not a record is reported.
local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local readCounters = require("../../src/modules/inbox/readCounters")
local readDeliveries = require("../../src/modules/inbox/readDeliveries")
local readFloor = require("../../src/modules/inbox/readFloor")
local readRecord = require("../../src/core/record/readRecord")

local function readStored(world: WorldTypes.World, violations: { TransferTypes.Violation }): { TransferTypes.Stored }
    local stored: { TransferTypes.Stored } = {}
    for _, key in world.backend.keys(TransferFormat.PLAYER_STORE) do
        local record = readRecord((world.backend.read(TransferFormat.PLAYER_STORE, key)))
        if record == nil then
            table.insert(violations, { id = "CHECK", rule = "a stored value is not a record", detail = key })
        else
            local zones = record.zones
            local name = "player/" .. key
            table.insert(stored, {
                name = name,
                record = record,
                sent = readCounters(zones[InboxFormat.ZONE_SENT]),
                applied = readCounters(zones[InboxFormat.ZONE_APPLIED]),
                appliedFloor = readFloor(zones[InboxFormat.ZONE_APPLIED_FLOOR]),
                outbox = readDeliveries(zones[InboxFormat.ZONE_OUTBOX], name, true),
                inbox = readDeliveries(zones[InboxFormat.ZONE_INBOX], name, false),
                parked = readDeliveries(zones[InboxFormat.ZONE_PARKED], name, false),
            })
        end
    end
    return stored
end

return readStored
