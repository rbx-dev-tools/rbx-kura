-- Trades page: what the key of a record holds of its trades, for support: the outcomes it keeps
-- and the trade in the middle.
local Transactions = require("../../../../modules/transactions")

return function(transactions: Transactions.Transactions, userId: number): { string }
    --- page
    -- A player's last trades, from one read of their key, wherever they play.
    local lines: { string } = {}
    local listed = transactions.listAsync(userId)
    if listed.ok then
        for _, trade in listed.value.resolved do -- the oldest first
            table.insert(lines, `{trade.id} {trade.outcome}`) -- "a.1 applied"
        end
        local open = listed.value.pending -- a trade waiting for its decision
        if open ~= nil then
            table.insert(lines, `{open.id} waiting, {#open.steps} step(s) here`)
        end
    end
    --- end
    return lines
end
