-- The part of one step of `applySteps` that runs game code (requirements A12, A19, A26): the
-- step's `run` (an operation's, or the edit of an update step), the totals and uniques of its
-- slice, the slice's validator and serializer through `checkSlice`, and the operation's `once` and
-- `marker`. `applySteps` calls it through `callGame`, so one coroutine covers every function of
-- the game the step calls, and a raise or a yield in any of them refuses the step with nothing
-- changed. A marker that is not a name of 1 to `MAX_NAME_LENGTH` characters raises here.
local MarkerFormat = require("../operations/MarkerFormat")
local OperationTypes = require("../operations/OperationTypes")
local SliceTypes = require("../slices/SliceTypes")
local StoreTypes = require("./StoreTypes")
local checkSlice = require("../slices/checkSlice")
local runOperation = require("../operations/runOperation")

local function runStep(
    run: OperationTypes.Run,
    once: OperationTypes.Once?,
    marker: OperationTypes.Once?,
    entry: SliceTypes.Entry,
    old: unknown,
    args: unknown,
    settings: OperationTypes.WriteSettings
): StoreTypes.Ran
    local outcome = runOperation(run, entry, old, args, settings)
    local ran: StoreTypes.Ran = { outcome = outcome, refusal = nil, detail = nil, once = nil, marker = nil }
    if not outcome.applied then
        return ran
    end
    if outcome.changed then
        ran.refusal, ran.detail = checkSlice(entry, outcome.data)
    end
    if ran.refusal == nil and once ~= nil then
        ran.once = once(args)
    end
    if ran.refusal == nil and marker ~= nil then
        local name: unknown = marker(args)
        if type(name) ~= "string" or name == "" or #name > MarkerFormat.MAX_NAME_LENGTH then
            error(`a marker is a name of 1 to {MarkerFormat.MAX_NAME_LENGTH} characters, got {tostring(name)}`, 0)
        end
        ran.marker = name
    end
    return ran
end

return runStep
