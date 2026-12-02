-- Deposits one entry into the inbox of its target's key and says what became of it (design 11.3,
-- step 3). Yields. The caller is the owner of the source, or a tool: nothing here needs a session.
--
-- A transform that cancels has only given an opinion about this server's read cache (design 6.5,
-- requirement P7). So a cancel is believed only when the same decision is made on a fresh read:
-- "already applied" or "already there" then count as delivered, a full inbox, an erased record and
-- an entry below the floor of a target that forgot its source as what they are. When the fresh
-- read contradicts the cancel, the cache was stale and the call is sent again. A call that raises
-- may have landed: it is "Failed" here, and the next try answers "already there".
local InboxFormat = require("./InboxFormat")
local InboxTypes = require("./InboxTypes")
local NamingTypes = require("../../core/naming/NamingTypes")
local ServiceTypes = require("../../core/services/ServiceTypes")
local decideDeposit = require("./decideDeposit")
local depositTransform = require("./depositTransform")
local safeRun = require("../../libraries/safeRun")
local stampWritten = require("../../core/record/stampWritten")

local function settled(decision: InboxTypes.DepositDecision): InboxTypes.DepositOutcome
    if decision == "AlreadyApplied" or decision == "AlreadyThere" then
        return "Delivered"
    elseif decision == "InboxFull" then
        return "InboxFull"
    elseif decision == "Erased" then
        return "Erased"
    elseif decision == "TooOld" then
        return "TooOld"
    end
    return "Failed"
end

local function deposit(
    services: ServiceTypes.Services,
    place: NamingTypes.Name,
    entry: InboxTypes.Delivery,
    limits: InboxTypes.Limits
): InboxTypes.DepositOutcome
    local written = stampWritten(services)
    local store = services.dataStores.get(place.store)
    for _ = 1, InboxFormat.DEPOSIT_CONFIRM_TRIES do
        local seen: InboxTypes.DepositSeen = {}
        local transform = depositTransform(entry, limits, written, seen)
        local returned: unknown = nil
        local raised = safeRun(function()
            returned = store:UpdateAsync(place.key, transform)
        end)
        if raised ~= nil then
            return "Failed"
        end
        local decision = seen.decision
        if decision == nil then
            return "Failed"
        elseif decision == "Added" then
            -- The transform returned a record. The call returns what the key now holds: nil
            -- would mean the write was dropped.
            return if returned ~= nil then "Delivered" else "Failed"
        elseif seen.problem ~= nil then
            services.report.warn(`inbox: the deposit transform threw: {seen.problem}`)
            return "Failed"
        end

        local confirmed: InboxTypes.DepositDecision = "Corrupt"
        local unread = safeRun(function()
            local fresh = services.dataStores.getFresh(place.store, place.key)
            confirmed = decideDeposit(fresh, entry, limits, written)
        end)
        if unread ~= nil then
            return "Failed"
        elseif confirmed == decision then
            if decision == "Corrupt" then
                services.report.count("inbox.deposit.corruptTarget", 1)
            end
            return settled(decision)
        elseif confirmed ~= "Added" then
            return settled(confirmed)
        end
        -- The cached value said no and the key says yes: send the call again.
    end
    return "Failed"
end

return deposit
