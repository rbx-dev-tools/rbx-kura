-- What a change of one slice moved, measured as the core's `runOperation` does: the differences
-- of the declared totals, the unique ids in and out, and whether value left (a total went down or
-- a unique id is gone).
local StandinTypes = require("./StandinTypes")

export type Moved = {
    deltas: { [string]: number },
    uniquesIn: { string },
    uniquesOut: { string },
    exit: boolean,
}

local function measure(
    slice: StandinTypes.SliceDefinition,
    data: unknown
): ({ [string]: number }, { [string]: boolean })
    local totals: { [string]: number } = {}
    local declared: { [string]: (data: unknown) -> number } = slice.totals or {}
    for name, total in declared do
        totals[name] = total(data)
    end
    local uniques: { [string]: boolean } = {}
    local list = slice.uniques
    if list ~= nil then
        for id, held in list(data) do
            if held then
                uniques[id] = true
            end
        end
    end
    return totals, uniques
end

local function standinMeasure(slice: StandinTypes.SliceDefinition, before: unknown, after: unknown): Moved
    local totalsBefore, uniquesBefore = measure(slice, before)
    local totalsAfter, uniquesAfter = measure(slice, after)
    local deltas: { [string]: number } = {}
    local exit = false
    for total, amount in totalsAfter do
        local moved = amount - (totalsBefore[total] or 0)
        if moved ~= 0 then
            deltas[total] = moved
            exit = exit or moved < 0
        end
    end
    local uniquesIn: { string }, uniquesOut: { string } = {}, {}
    for id in uniquesAfter do
        if not uniquesBefore[id] then
            table.insert(uniquesIn, id)
        end
    end
    for id in uniquesBefore do
        if not uniquesAfter[id] then
            table.insert(uniquesOut, id)
        end
    end
    table.sort(uniquesIn)
    table.sort(uniquesOut)
    return { deltas = deltas, uniquesIn = uniquesIn, uniquesOut = uniquesOut, exit = exit or #uniquesOut > 0 }
end

return standinMeasure
