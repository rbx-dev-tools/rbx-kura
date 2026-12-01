-- Applies named operations to one record a game names by its id, all or nothing, synchronously
-- (requirements A1, A3, A4). A single `apply` is one step. The work is in `applySteps`; this
-- finds the session: every step must name the same record, and that record must be loaded.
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
): (StoreTypes.Outcome, { unknown })
    local none: { unknown } = {}
    local first = steps[1]
    if first == nil then
        return { ok = true, value = none }, none
    end
    for _, step in steps do
        if step.id ~= first.id then
            return refuse("SeveralRecords"), none
        end
    end
    local session = context.held[first.id]
    if session == nil then
        return refuse("NotLoaded"), none
    end
    local outcome, results = applySteps(context, session, steps, nil, "game", "keep", nil)
    return outcome, results
end

return applyAll
