-- Runs an operation, or the edit of an update step, on a value of its slice, and measures what it
-- moved: the differences of the declared totals and the unique ids that came in or went out
-- (requirements A3, A4, A19). It commits nothing. The amounts are computed, so an operation cannot
-- declare one it did not move.
--
-- `run` gets what the writing mode gives it (`runWrite`, design 19.2). A new value is frozen here,
-- before it is measured, when the slice freezes its values: its tables then join the caches of the
-- totals and of the check (design 19.3, 19.4), and a later step of the same `applyAll` cannot
-- change it in place. A run that returns the value it was given changes nothing (design 20.5).
local OperationTypes = require("./OperationTypes")
local SliceTypes = require("../slices/SliceTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local measureTotals = require("../slices/measureTotals")
local runWrite = require("./runWrite")

local function runOperation(
    run: OperationTypes.Run,
    slice: SliceTypes.Entry,
    data: unknown,
    args: unknown,
    settings: OperationTypes.WriteSettings
): OperationTypes.Outcome
    local written = runWrite(settings, run, data, args)
    local new = written.new
    local deltas: { [string]: number } = {}
    local uniquesIn: { string }, uniquesOut: { string } = {}, {}
    local outcome: OperationTypes.Outcome = {
        applied = new ~= nil,
        changed = new ~= nil and new ~= data,
        data = if new ~= nil then new else data,
        result = written.result,
        deltas = deltas,
        uniquesIn = uniquesIn,
        uniquesOut = uniquesOut,
        balances = {},
        seconds = written.seconds,
        difference = written.difference,
    }
    if new == nil then
        return outcome
    end
    if not outcome.changed then
        outcome.balances = measureTotals(slice, data).totals
        return outcome
    end
    if slice.freezeValues then
        deepFreeze(new)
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
    outcome.balances = after.totals
    return outcome
end

return runOperation
