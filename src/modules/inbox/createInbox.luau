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
local KuraTypes = require("../../KuraTypes")
local endSource = require("./endSource")
local limitsOf = require("./limitsOf")
local mergeInbox = require("./mergeInbox")
local readDeliveries = require("./readDeliveries")
local resolveLoad = require("./resolveLoad")
local send = require("./send")
local settleSave = require("./settleSave")
local transfer = require("./transfer")
local withdraw = require("./withdraw")

local function createInbox(store: KuraTypes.Store, config: InboxTypes.Config?): (InboxTypes.Inbox, InboxTypes.State)
    local host = store.host
    local state: InboxTypes.State = {
        host = host,
        raise = host.services.report.fail,
        limits = limitsOf(config),
        transfers = {},
        sources = {},
        savedApplied = {},
        creditedAt = {},
        firstSeq = function(id: KuraTypes.Id): number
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
            InboxFormat.ZONE_SENT_FLOOR,
            InboxFormat.ZONE_APPLIED_FLOOR,
        },
        merge = mergeInbox,
        afterSave = function(
            session: KuraTypes.Session,
            outcome: KuraTypes.SaveOutcome,
            seen: { [string]: unknown },
            save: KuraTypes.SaveContext
        )
            settleSave(state, session, outcome, seen, save)
        end,
        resolveOnLoad = function(session: KuraTypes.Session, seen: { [string]: unknown }): boolean
            return resolveLoad(state, session, seen)
        end,
    })
    host.ended(function(session: KuraTypes.Session)
        endSource(state, session)
    end)

    local function zoneOf(id: KuraTypes.Id, zone: string): { [string]: InboxTypes.Delivery }
        local session = host.sessionOf(host.recordOf(id))
        if session == nil then
            return {}
        end
        return readDeliveries(host.zone(session, zone), session.record, zone == InboxFormat.ZONE_OUTBOX)
    end

    local inbox: InboxTypes.Inbox = {
        transfer = function(definition: InboxTypes.TransferDefinition): InboxTypes.Transfer
            return transfer(state, definition)
        end,
        send = function(
            fromId: KuraTypes.Id,
            toId: KuraTypes.Id,
            declared: InboxTypes.Transfer,
            args: unknown
        ): KuraTypes.Pending<nil>
            return send(state, fromId, toId, declared, args)
        end,
        parked = function(id: KuraTypes.Id): { [string]: InboxTypes.Delivery }
            return zoneOf(id, InboxFormat.ZONE_PARKED)
        end,
        outgoing = function(id: KuraTypes.Id): { [string]: InboxTypes.Delivery }
            return zoneOf(id, InboxFormat.ZONE_OUTBOX)
        end,
        withdraw = function(id: KuraTypes.Id, key: string): KuraTypes.Result<nil>
            return withdraw(state, id, key)
        end,
    }
    -- The state is returned for the modules built on this one (dropped items) and for specs.
    return inbox, state
end

return createInbox
