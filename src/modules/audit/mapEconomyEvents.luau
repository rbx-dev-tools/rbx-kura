-- The economy events of AnalyticsService one audit event stands for (design 11.5): one per total
-- that moved, a source when the total rose and a sink when it fell, with the balance after the
-- operation. Pure. Returns the calls, in the order of the total names, and how many totals had
-- to be skipped because the event carries no balance for them.
--
-- An event about a record that is not a player's logs nothing: the platform logs for a player.
local AuditFormat = require("./AuditFormat")
local AuditTypes = require("./AuditTypes")

local function mapEconomyEvents(
    event: AuditTypes.OperationEvent,
    config: AuditTypes.AnalyticsConfig
): ({ AuditTypes.EconomyCall }, number)
    local calls: { AuditTypes.EconomyCall } = {}
    local userId = event.id
    if type(userId) ~= "number" then
        return calls, 0
    end
    local names: { string } = {}
    for name in event.deltas do
        table.insert(names, name)
    end
    table.sort(names)

    local currencies, balances = config.currencies, event.balances
    local skuOf = config.skuOf
    local skipped = 0
    for _, name in names do
        local delta = event.deltas[name]
        local currency: string? = if currencies ~= nil then currencies[name] else name
        if delta ~= 0 and currency ~= nil then
            local balance = if balances ~= nil then balances[name] else nil
            if balance == nil then
                skipped += 1
            else
                local call: AuditTypes.EconomyCall = {
                    userId = userId,
                    flow = if delta > 0 then "Source" else "Sink",
                    currency = currency,
                    amount = math.abs(delta),
                    -- The platform refuses a negative balance.
                    endingBalance = math.max(0, balance),
                    transactionType = event.category or AuditFormat.DEFAULT_TRANSACTION_TYPE,
                    itemSku = if skuOf ~= nil then skuOf(event) else nil,
                }
                table.insert(calls, call)
            end
        end
    end
    return calls, skipped
end

return mapEconomyEvents
