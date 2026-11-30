-- Runs named operations on the memory of one session, all or nothing, as the core's `applySteps`
-- does: every step runs on what the steps before it made, and nothing is kept unless all of them
-- were accepted. With `commit` false nothing is kept at all: a trial that says whether the steps
-- would apply now and which slices they touch. This is what the transactions module asks of a
-- host beyond `apply`.
local StandinTypes = require("./StandinTypes")
local deepFreeze = require("../../src/libraries/deepFreeze")
local standinExitRefusal = require("./standinExitRefusal")
local standinMeasure = require("./standinMeasure")
local tryCall = require("../../src/modules/inbox/tryCall")

local function refused(reason: string, detail: unknown?): StandinTypes.Tried
    return { ok = false, reason = reason, detail = detail, slices = {} }
end

local function standinSteps(
    context: StandinTypes.Context,
    memory: StandinTypes.Memory,
    steps: { StandinTypes.Step },
    commit: boolean
): StandinTypes.Tried
    if memory.state == "Ended" then
        return refused("NotLoaded")
    elseif memory.state == "Releasing" then
        return refused("Releasing")
    end
    local working: { [string]: unknown } = {}
    local touched: { string } = {}
    local exits: { [string]: boolean } = {}
    for _, step in steps do
        local operation = context.operations[step.operation]
        if operation == nil then
            return refused("UnknownOperation", step.operation)
        end
        local key = operation.slice
        local before = working[key]
        if before == nil then
            before = memory.data[key]
        end
        local new: unknown, result: unknown = nil, nil
        local raised = tryCall(function()
            new, result = operation.run(before, step.args)
        end)
        if raised ~= nil then
            return refused("Raised", raised)
        elseif new == nil then
            return refused("Refused", result)
        end
        if working[key] == nil then
            table.insert(touched, key)
        end
        working[key] = new
        if standinMeasure(context.slices[key], before, new).exit then
            exits[key] = true
        end
    end
    table.sort(touched)
    if next(exits) ~= nil then
        local closed = standinExitRefusal(context, memory, nil)
        for _, key in touched do
            if exits[key] then
                closed = closed or standinExitRefusal(context, memory, key)
            end
        end
        if closed ~= nil then
            return refused(closed)
        end
    end
    if commit then
        for _, key in touched do
            local new = working[key]
            deepFreeze(new)
            memory.data[key] = new
        end
    end
    return { ok = true, slices = touched }
end

return standinSteps
