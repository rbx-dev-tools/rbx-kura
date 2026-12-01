-- Applies named operations to one record a game names by its id, all or nothing, synchronously
-- (requirements A1, A3, A4). A single `apply` is one step. The work is in `applySteps`; this
-- finds the session: every step must name the same record, and that record must be loaded.
--
-- Answers the outcome, the results of the steps, and, once they were kept, the value each step's
-- slice holds, frozen, what `read` answers right after (A22): a game reads nothing after a change.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local applySteps = require("./applySteps")

local function refuse(reason: PlayerDataTypes.Reason): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = nil, value = nil }
end

local function applyAll(
    context: SessionTypes.Context,
    steps: { PlayerDataTypes.Step }
): (StoreTypes.Outcome, { unknown }, { unknown })
    local none: { unknown } = {}
    local first = steps[1]
    if first == nil then
        return { ok = true, value = none }, none, none
    end
    for _, step in steps do
        if step.id ~= first.id then
            return refuse("SeveralRecords"), none, none
        end
    end
    local session = context.held[first.id]
    if session == nil then
        return refuse("NotLoaded"), none, none
    end
    local outcome, results = applySteps(context, session, steps, nil, "game", "keep", nil)
    local data: { unknown } = {}
    if outcome.ok then
        for index, step in steps do
            local key = if step.kind == "update" then step.slice else context.operations[step.operation].slice
            data[index] = session.data[key]
        end
    end
    return outcome, results, data
end

return applyAll
