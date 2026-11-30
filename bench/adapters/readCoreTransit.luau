-- The transfers that wait in a record of the core, by the id the test game gave them: the entries
-- of its outbox (sent, not yet acknowledged by the target), of its inbox (deposited, not yet
-- credited) and of its parked zone (refused by the credit for good). A debit whose credit waits
-- there is in transit, not destroyed (`AdapterTypes.StoredProfile.inTransit`).
local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local asTable = require("../../src/libraries/asTable")
local readDeliveries = require("../../src/modules/inbox/readDeliveries")

local ZONES = { InboxFormat.ZONE_OUTBOX, InboxFormat.ZONE_INBOX, InboxFormat.ZONE_PARKED }

local function readCoreTransit(zones: { [string]: unknown }): { [string]: boolean }
    local waiting: { [string]: boolean } = {}
    for _, zone in ZONES do
        for _, delivery in readDeliveries(zones[zone]) do
            local args = asTable(delivery.args)
            local id = if args then args.id else nil
            if type(id) == "string" then
                waiting[id] = true
            end
        end
    end
    return waiting
end

return readCoreTransit
