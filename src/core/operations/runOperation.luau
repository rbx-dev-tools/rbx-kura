-- Runs an operation, or the edit of an update step, on a value of its slice, and measures what it
-- moved: the differences of its amounts and the unique ids that came in or went out, by valuable
-- (requirements A3, A4, A19). It commits nothing. The amounts are computed, so an operation cannot
-- declare one it did not move.
--
-- `run` gets what the writing mode gives it (`runWrite`, design 19.2). A new value is frozen here,
-- before it is measured, when the slice freezes its values: its tables then join the caches of the
-- valuables and of the check (design 19.3, 19.4), and a later step of the same `applyAll` cannot
-- change it in place. A run that returns the value it was given changes nothing (design 20.5).
local OperationTypes = require("./OperationTypes")
local SliceTypes = require("../slices/SliceTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local measureValuables = require("../slices/measureValuables")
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
    local uniquesIn: { [string]: { string } }, uniquesOut: { [string]: { string } } = {}, {}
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
        outcome.balances = measureValuables(slice, data).amounts
        return outcome
    end
    if slice.freezeValues then
        deepFreeze(new)
    end
    local before, after = measureValuables(slice, data), measureValuables(slice, new)
    for name, amount in after.amounts do
        local difference = amount - (before.amounts[name] or 0)
        if difference ~= 0 then
            deltas[name] = difference
        end
    end
    for name, held in after.uniques do
        local was: { [string]: boolean } = before.uniques[name] or {}
        local came: { string }, went: { string } = {}, {}
        for id in held do
            if not was[id] then
                table.insert(came, id)
            end
        end
        for id in was do
            if not held[id] then
                table.insert(went, id)
            end
        end
        if #came > 0 then
            table.sort(came)
            uniquesIn[name] = came
        end
        if #went > 0 then
            table.sort(went)
            uniquesOut[name] = went
        end
    end
    outcome.balances = after.amounts
    return outcome
end

return runOperation
