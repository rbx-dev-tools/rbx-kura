-- The sweep of orphan transactions (requirement T6): clears each decision key of the list it is
-- given, one after the other. Yields. A tool lists the keys of the decision store that are older
-- than `TX_SWEEP_SECONDS` and hands them here; nothing sweeps unattended in version 1.
local Kura = require("./roblox_packages/Kura")
local TransactionTypes = require("./TransactionTypes")
local sweepTransaction = require("./sweepTransaction")
local exhaustiveMatch = Kura.internal.exhaustiveMatch

local function sweepTransactionsAsync(ports: TransactionTypes.SweepPorts, ids: { string }): TransactionTypes.SweepReport
    local report: TransactionTypes.SweepReport = { removed = {}, left = {}, absent = {} }
    for _, id in ids do
        local result: TransactionTypes.SweepResult = sweepTransaction(ports, id)
        if result == "removed" then
            table.insert(report.removed, id)
        elseif result == "absent" then
            table.insert(report.absent, id)
        elseif result == "left" then
            table.insert(report.left, id)
        else
            exhaustiveMatch(result)
        end
    end
    return report
end

return sweepTransactionsAsync
