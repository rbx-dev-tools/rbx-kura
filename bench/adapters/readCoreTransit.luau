-- The transfers that wait in a record of the core, by the id the test game gave them: the entries
-- of its outbox (sent, not yet acknowledged by the target), of its inbox (deposited, not yet
-- credited) and of its parked zone (refused by the credit for good), and the orders that wait in it
-- (a credit `order/<id>`, a refund by its purchase id). A debit whose credit waits there is in
-- transit, not destroyed (`AdapterTypes.StoredProfile.inTransit`). The intents of the guild
-- (design 34.5) wait there too: a deposit taken or a withdrawal not given yet.
local CoreAdapterFormat = require("./CoreAdapterFormat")
local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local SharedFormat = require("../../src/modules/shared/SharedFormat")
local asTable = require("../../src/libraries/asTable")
local readCoreOrders = require("./readCoreOrders")
local readDeliveries = require("../../src/modules/inbox/readDeliveries")
local readZone = require("../../src/modules/shared/readZone")

-- The zone of the guild of the test game in a record: its intents wait for the shared key (P6).
local SHARED_ZONE = SharedFormat.ZONE_PREFIX .. CoreAdapterFormat.GUILD_KIND

local ZONES = { InboxFormat.ZONE_OUTBOX, InboxFormat.ZONE_INBOX, InboxFormat.ZONE_PARKED }

local function readCoreTransit(zones: { [string]: unknown }): { [string]: boolean }
    local waiting: { [string]: boolean } = {}
    for _, zone in ZONES do
        -- Only the arguments are read: which record holds the zone does not matter here.
        for _, delivery in readDeliveries(zones[zone], "", zone == InboxFormat.ZONE_OUTBOX) do
            local args = asTable(delivery.args)
            local id = if args then args.id else nil
            if type(id) == "string" then
                waiting[id] = true
            end
        end
    end
    local shared = readZone(zones[SHARED_ZONE])
    if shared ~= nil then
        for _, intent in shared.intents do
            local args = asTable(intent.args)
            local id = if args then args.id else nil
            if type(id) == "string" then
                waiting[id] = true
            end
        end
    end
    for _, order in readCoreOrders(zones) do
        local args = asTable(order.args)
        local id = if args then args.id else nil
        if order.kind == "apply" and type(id) == "string" then
            waiting[id] = true
        end
    end
    return waiting
end

return readCoreTransit
