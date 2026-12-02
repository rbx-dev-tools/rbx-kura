-- Builds the transfers module on an instance of the core (design 11.1, 11.3): registers its
-- plug-in and returns its API. A game without transfers never calls this, and its records carry
-- none of the zones.
--
--   local inbox = createInbox(store)
--   local giftCoins = inbox.transfer({ name = "Coins.gift", debit = giveCoins, credit = receiveCoins })
--   local gift = inbox.send(fromUserId, toUserId, giftCoins, { amount = 50 })
--   gift.settled(function(result) end)
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local Kura = require("./roblox_packages/Kura")
local endSource = require("./endSource")
local mergeInbox = require("./mergeInbox")
local readDeliveries = require("./readDeliveries")
local resolveLoad = require("./resolveLoad")
local send = require("./send")
local settleSave = require("./settleSave")
local transfer = require("./transfer")
local withdraw = require("./withdraw")

local function createInbox(store: Kura.Store, config: InboxTypes.Config?): (InboxTypes.Inbox, InboxTypes.State)
    local host = store.host
    local state: InboxTypes.State = {
        host = host,
        raise = host.services.report.fail,
        limits = {
            inboxMaxEntries = (config and config.inboxMaxEntries) or InboxFormat.INBOX_MAX_ENTRIES,
            inboxMaxPerSender = (config and config.inboxMaxPerSender) or InboxFormat.INBOX_MAX_PER_SENDER,
            outboxMaxEntries = (config and config.outboxMaxEntries) or InboxFormat.OUTBOX_MAX_ENTRIES,
        },
        transfers = {},
        sources = {},
        savedApplied = {},
        firstSeq = function(id: Kura.Id): number
            local info = store.info(id)
            local created = if info ~= nil then info.created else nil
            return if created ~= nil then math.floor(created * 1000 + 0.5) else 0
        end,
    }

    host.register({
        name = "inbox",
        movesValue = true,
        zones = {
            InboxFormat.ZONE_SENT,
            InboxFormat.ZONE_APPLIED,
            InboxFormat.ZONE_OUTBOX,
            InboxFormat.ZONE_PARKED,
            InboxFormat.ZONE_INBOX,
        },
        merge = mergeInbox,
        afterSave = function(
            session: Kura.Session,
            outcome: Kura.SaveOutcome,
            seen: { [string]: unknown },
            save: Kura.SaveContext
        )
            settleSave(state, session, outcome, seen, save)
        end,
        resolveOnLoad = function(session: Kura.Session, seen: { [string]: unknown }): boolean
            return resolveLoad(state, session, seen)
        end,
    })
    host.ended(function(session: Kura.Session)
        endSource(state, session)
    end)

    local function zoneOf(id: Kura.Id, zone: string): { [string]: InboxTypes.Delivery }
        local session = host.sessionOf(host.recordOf(id))
        if session == nil then
            return {}
        end
        return readDeliveries(host.zone(session, zone))
    end

    local inbox: InboxTypes.Inbox = {
        transfer = function(definition: InboxTypes.TransferDefinition): InboxTypes.Transfer
            return transfer(state, definition)
        end,
        send = function(
            fromId: Kura.Id,
            toId: Kura.Id,
            declared: InboxTypes.Transfer,
            args: unknown
        ): Kura.Pending<nil>
            return send(state, fromId, toId, declared, args)
        end,
        parked = function(id: Kura.Id): { [string]: InboxTypes.Delivery }
            return zoneOf(id, InboxFormat.ZONE_PARKED)
        end,
        outgoing = function(id: Kura.Id): { [string]: InboxTypes.Delivery }
            return zoneOf(id, InboxFormat.ZONE_OUTBOX)
        end,
        withdraw = function(id: Kura.Id, key: string): Kura.Result<nil>
            return withdraw(state, id, key)
        end,
    }
    -- The state is returned for the modules built on this one (dropped items) and for specs.
    return inbox, state
end

return createInbox
