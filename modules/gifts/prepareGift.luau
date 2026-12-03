-- Keeps the receiver a giver chose for a gift product in the giver's record, and saves it, before
-- the game prompts the purchase (design 32.6, requirement A33). Yields while the save runs.
--
-- Every check comes before the change, so a refusal changes nothing: "Invalid" (a receiver id
-- that cannot name a record, `host.checkTarget`), "NotLoaded" (the giver has no
-- session here), "SameRecord", "NoTarget", "NotConfirmed" (value may not leave the record now),
-- what the game's `allow` hooks answer, asked
-- about the debit of the product's transfer with no arguments and the receiver as counterpart. The intent is then one change
-- of a zone, and the save is the game's forced save (`saveAsync`), with its limit per record (E6):
-- "SaveFailed" when it did not land or was refused by that limit, "SaveUnknown", "NotOwned". The
-- intent stays in memory whatever the save answered, and the next save carries it.
local GiftFormat = require("./GiftFormat")
local GiftTypes = require("./GiftTypes")
local Kura = require("./roblox_packages/Kura")
local readIntents = require("./readIntents")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function prepareGift(
    context: GiftTypes.Context,
    giverId: Kura.Id,
    receiverId: Kura.Id,
    productId: number
): Kura.Result<nil>
    local host = context.host
    local product = context.products[productId]
    if product == nil then
        error(`gifts: the product {productId} is not sold as a gift: call gifts.product first`, 3)
    end
    local from = host.recordOf(giverId)
    local badTarget = host.checkTarget(receiverId)
    if badTarget ~= nil then
        return { ok = false, reason = "Invalid", detail = badTarget }
    end
    local to = host.recordOf(receiverId)
    local session = host.sessionOf(from)
    if session == nil then
        return { ok = false, reason = "NotLoaded" }
    elseif from == to then
        return { ok = false, reason = "SameRecord" }
    elseif host.locate(to) == nil then
        return { ok = false, reason = "NoTarget" }
    elseif not host.canMoveValue(session) then
        return { ok = false, reason = "NotConfirmed" }
    end
    local closed: Kura.Reason? = host.allow(session, product.transfer.debit, to)
    if closed ~= nil then
        return { ok = false, reason = closed }
    end
    -- A new table: a zone is replaced, never changed in place.
    local intents = readIntents(host.zone(session, GiftFormat.ZONE))
    intents[tostring(productId)] = { to = receiverId }
    host.setZone(session, GiftFormat.ZONE, intents)
    host.services.report.count(GiftFormat.COUNT_PREPARED, 1)

    local outcome: Kura.SaveOutcome = context.store.saveAsync(giverId)
    if outcome == "Saved" then
        return { ok = true, value = nil }
    elseif outcome == "Unknown" then
        return { ok = false, reason = "SaveUnknown" }
    elseif outcome == "NotOwned" then
        return { ok = false, reason = "NotOwned" }
    elseif outcome == "Failed" then
        return { ok = false, reason = "SaveFailed" }
    end
    return exhaustiveMatch(outcome)
end

return prepareGift
