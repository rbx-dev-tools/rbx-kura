-- How many markers a record would hold with those it keeps and those a change sets: the bound of
-- the zone is checked on this count (requirement A26, `MarkerFormat.MAX_MARKERS`).
local function countMarkers(known: { [string]: number }, marked: { [string]: boolean }): number
    local count = 0
    for _ in known do
        count += 1
    end
    for name in marked do
        if known[name] == nil then
            count += 1
        end
    end
    return count
end

return countMarkers
