-- Whether a change lets value out of the record: it lowers a declared total, or drops a unique
-- item (requirement A3). Such a change needs value free to move; the developer declares nothing per
-- operation, the measure decides.
local function classifyFlow(deltas: { [string]: number }, uniquesOut: { string }): boolean
    for _, difference in deltas do
        if difference < 0 then
            return true
        end
    end
    return #uniquesOut > 0
end

return classifyFlow
