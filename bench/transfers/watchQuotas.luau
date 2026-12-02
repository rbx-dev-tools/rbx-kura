-- Holds every committed write of the player store to the quotas of T3: entries in an inbox,
-- entries of one sender among them, entries in an outbox. Checked at the commit, on the service,
-- so a quota passed for an instant is seen. Returns the list it fills.
local InboxFormat = require("../../src/modules/inbox/InboxFormat")
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local TransferFormat = require("./TransferFormat")
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local readDeliveries = require("../../src/modules/inbox/readDeliveries")
local readRecord = require("../../src/core/record/readRecord")

local function count(entries: { [string]: InboxTypes.Delivery }): (number, number)
    local total, most = 0, 0
    local bySender: { [string]: number } = {}
    for _, entry in entries do
        total += 1
        bySender[entry.from] = (bySender[entry.from] or 0) + 1
        most = math.max(most, bySender[entry.from])
    end
    return total, most
end

local function watchQuotas(world: WorldTypes.World, limits: InboxTypes.Config?): { TransferTypes.QuotaBreach }
    local inboxMax = (limits and limits.inboxMaxEntries) or InboxFormat.INBOX_MAX_ENTRIES
    local senderMax = (limits and limits.inboxMaxPerSender) or InboxFormat.INBOX_MAX_PER_SENDER
    local outboxMax = (limits and limits.outboxMaxEntries) or InboxFormat.OUTBOX_MAX_ENTRIES
    local breaches: { TransferTypes.QuotaBreach } = {}
    world.watchCommits(function(commit)
        local record = if commit.store == TransferFormat.PLAYER_STORE then readRecord(commit.value) else nil
        if record == nil then
            return
        end
        local waiting, fromOne =
            count(readDeliveries(record.zones[InboxFormat.ZONE_INBOX], "player/" .. commit.key, false))
        local leaving = count(readDeliveries(record.zones[InboxFormat.ZONE_OUTBOX], "player/" .. commit.key, true))
        local detail: string? = nil
        if waiting > inboxMax then
            detail = `{waiting} entries in the inbox, the quota is {inboxMax}`
        elseif fromOne > senderMax then
            detail = `{fromOne} entries of one sender in the inbox, the quota is {senderMax}`
        elseif leaving > outboxMax then
            detail = `{leaving} entries in the outbox, the quota is {outboxMax}`
        end
        if detail ~= nil then
            table.insert(breaches, { t = world.scheduler.now(), key = commit.key, detail = detail })
        end
    end)
    return breaches
end

return watchQuotas
