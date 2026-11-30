-- The median of a list of numbers; 0 for an empty list.
local function median(values: { number }): number
    if #values == 0 then
        return 0
    end
    local sorted = table.clone(values)
    table.sort(sorted)
    local middle = (#sorted + 1) // 2
    return if #sorted % 2 == 1 then sorted[middle] else (sorted[middle] + sorted[middle + 1]) / 2
end

return median
