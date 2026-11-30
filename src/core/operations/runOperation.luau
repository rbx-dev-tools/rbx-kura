-- Runs an operation on a value of its slice, and measures what it moved: the differences of the
-- declared totals and the unique ids that came in or went out (requirements A3, A4). Pure: it
-- commits nothing. The amounts are computed, so an operation cannot declare one it did not move.
local OperationTypes = require("./OperationTypes")
local SliceTypes = require("../slices/SliceTypes")
local measureTotals = require("../slices/measureTotals")

local function runOperation(
    operation: OperationTypes.Entry,
    slice: SliceTypes.Entry,
    data: unknown,
    args: unknown
): OperationTypes.Outcome
    local new, result = operation.run(data, args)
    local deltas: { [string]: number } = {}
    local uniquesIn: { string }, uniquesOut: { string } = {}, {}
    if new == nil then
        return {
            applied = false,
            data = data,
            result = result,
            deltas = deltas,
            uniquesIn = uniquesIn,
            uniquesOut = uniquesOut,
            balances = {},
        }
    end
    local before, after = measureTotals(slice, data), measureTotals(slice, new)
    for name, amount in after.totals do
        local difference = amount - (before.totals[name] or 0)
        if difference ~= 0 then
            deltas[name] = difference
        end
    end
    for id in after.uniques do
        if not before.uniques[id] then
            table.insert(uniquesIn, id)
        end
    end
    for id in before.uniques do
        if not after.uniques[id] then
            table.insert(uniquesOut, id)
        end
    end
    table.sort(uniquesIn)
    table.sort(uniquesOut)
    return {
        applied = true,
        data = new,
        result = result,
        deltas = deltas,
        uniquesIn = uniquesIn,
        uniquesOut = uniquesOut,
        balances = after.totals,
    }
end

return runOperation
