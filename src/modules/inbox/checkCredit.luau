-- Conservation, checked where it can be (design 11.3): a credit must raise the totals of its entry
-- by the amounts the debit took, move no other total, and bring in exactly the unique items the
-- debit took out (I1). Returns what does not match, or nil.
local InboxTypes = require("./InboxTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")

local function checkCredit(entry: InboxTypes.Delivery, applied: PlayerDataTypes.Moved): string?
    for total, amount in entry.amounts do
        local raised = applied.deltas[total] or 0
        if raised ~= amount then
            return `the total "{total}" moved by {raised}, the debit took {amount}`
        end
    end
    for total, moved in applied.deltas do
        if entry.amounts[total] == nil and moved ~= 0 then
            return `the total "{total}" moved by {moved}, the debit did not touch it`
        end
    end
    local carried: { string } = entry.uniques or {}
    if #applied.uniquesOut > 0 then
        return `the credit took the unique item "{applied.uniquesOut[1]}" out`
    elseif #carried ~= #applied.uniquesIn then
        return `the credit brought {#applied.uniquesIn} unique items in, the debit took {#carried}`
    end
    -- Both lists are sorted.
    for index, id in carried do
        if applied.uniquesIn[index] ~= id then
            return `the unique item "{id}" of the debit did not come in`
        end
    end
    return nil
end

return checkCredit
