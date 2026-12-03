-- The ports of `sweepTransactionsAsync` on one server: short sessions through the quiet load of the core
-- (`openSweepSession`), the decision store the transactions module of that server writes, and the
-- clock of the server. The one copy the trade scenarios (`createTradeNode`) and the sweep tool of
-- the core's adapter (`createCoreSweep`) both build their sweep on.
--
-- A module over several instances (design 36.7) names the records of an instance other than the
-- first "<storeName>:<record>": `others` gives the core of each of those instances by store name,
-- and such a name is opened on its instance. Each session is closed, and its zones read, by the
-- core that opened it.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local TransactionTypes = require("../../modules/transactions/TransactionTypes")
local openSweepSession = require("./openSweepSession")

local function sweepPortsOf(
    core: TradeTypes.SweepCore,
    decisions: TransactionTypes.DecisionStore,
    wait: (seconds: number) -> number,
    others: { [string]: TradeTypes.SweepCore }?
): TransactionTypes.SweepPorts
    local opened: { [KuraTypes.Session]: TradeTypes.SweepCore } = {}
    local function ownerOf(session: KuraTypes.Session): TradeTypes.SweepCore
        return opened[session] or core
    end
    return {
        decisions = decisions,
        open = function(name: string): (KuraTypes.Session?, string?)
            local cut = string.find(name, TransactionFormat.MEMBER_SEPARATOR, 1, true)
            local by: TradeTypes.SweepCore? = core
            local record = name
            if cut ~= nil then
                by = if others ~= nil then others[string.sub(name, 1, cut - 1)] else nil
                record = string.sub(name, cut + 1)
            end
            if by == nil then
                return nil, "Unknown"
            end
            local session: KuraTypes.Session?, reason: string? = openSweepSession(by, record)
            if session ~= nil then
                opened[session] = by
            end
            return session, reason
        end,
        close = function(session: KuraTypes.Session)
            local by = ownerOf(session)
            opened[session] = nil
            by.release(session)
        end,
        zone = function(session: KuraTypes.Session, name: string): unknown
            return ownerOf(session).host.zone(session, name)
        end,
        wait = wait,
    }
end

return sweepPortsOf
