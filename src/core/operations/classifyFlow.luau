-- Whether a change lets value out of the record: it lowers an amount, or drops a unique item no
-- step brings back in (requirement A3, design 35.4). Such a change needs value free to move; the
-- developer declares nothing per operation, the measure decides.
local function classifyFlow(deltas: { [string]: number }, gone: { string }): boolean
    for _, difference in deltas do
        if difference < 0 then
            return true
        end
    end
    return #gone > 0
end

return classifyFlow
