-- Keeps the `kept` most recent entries of an id -> order of arrival map (the purchase ids of the
-- receipts, the ids of the orders done): the highest orders, and the id to decide between equal
-- orders, so the result never depends on the order of iteration. Returns the table it was given
-- when nothing has to go.
local function keepNewest(receipts: { [string]: number }, kept: number): { [string]: number }
    local ids: { string } = {}
    for purchaseId in receipts do
        table.insert(ids, purchaseId)
    end
    if #ids <= kept then
        return receipts
    end
    table.sort(ids, function(a: string, b: string): boolean
        if receipts[a] ~= receipts[b] then
            return receipts[a] > receipts[b]
        end
        return a < b
    end)
    local trimmed: { [string]: number } = {}
    for index = 1, kept do
        trimmed[ids[index]] = receipts[ids[index]]
    end
    return trimmed
end

return keepNewest
