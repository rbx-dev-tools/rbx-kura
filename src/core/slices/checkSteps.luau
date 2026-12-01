-- The checks of one migration list that its declaration alone shows (design 30.6), for a slice
-- and for a retired slice: a step with both or neither of `up` and `move`, `reads` without `move`
-- or `move` without `reads`, `totals` or `loses` on a step that is not a move, a `loses` that names
-- no total of the move, a `down` on a move, a label that is not a string with text in it, a label
-- used twice in the slice, the reserved label "retired". Raises at the first, naming the slice and
-- the step. What needs every slice (a source, its label, a cycle) waits for the seal
-- (`sealDeclarations`). Returns the list, nil read as empty.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local asTable = require("../../libraries/asTable")
local stepName = require("./stepName")

local function checkReads(name: string, reads: unknown)
    local fields = asTable(reads)
    if fields == nil or next(fields) == nil then
        error(`{name} is a move with no slice in its reads: give reads = \{ <slice> = "<label>" \}`, 0)
    end
    for source, label in fields do
        if type(source) ~= "string" or source == "" or type(label) ~= "string" or label == "" then
            error(`{name} has reads that are not slice keys mapped to labels, both strings with text`, 0)
        end
    end
end

local function checkSteps(key: string, migrations: { PlayerDataTypes.Migration }?): { PlayerDataTypes.Migration }
    local list: { PlayerDataTypes.Migration } = migrations or {}
    local labels: { [string]: boolean } = {}
    for version, step in list do
        local label = step.label
        local name = stepName(key, version, if type(label) == "string" then label else nil)
        local isMove = step.move ~= nil
        if label ~= nil and (type(label) ~= "string" or label == "") then
            error(`slice "{key}" step {version} has a label that is not a string with text in it`, 0)
        elseif label ~= nil and labels[label] then
            error(`{name} uses the label "{label}", which an earlier step uses`, 0)
        elseif label == SliceFormat.RETIRED_LABEL then
            error(`{name} uses the label "{label}", kept for the step of a slice that left the game`, 0)
        elseif step.up ~= nil and isMove then
            error(`{name} has both up and move: a step is one or the other`, 0)
        elseif type(step.up) ~= "function" and type(step.move) ~= "function" then
            error(`{name} needs an up function, or a move function with its reads`, 0)
        elseif step.reads ~= nil and not isMove then
            error(`{name} has reads but no move function`, 0)
        elseif step.totals ~= nil and not isMove then
            error(`{name} declares totals but is not a move: totals check what a move takes`, 0)
        elseif step.loses ~= nil and not isMove then
            error(`{name} declares loses but is not a move`, 0)
        elseif step.down ~= nil and isMove then
            error(`{name} is a move and cannot declare a way back: it would need the other slice`, 0)
        end
        if isMove then
            checkReads(name, step.reads)
            local totals: { [string]: (slices: { [string]: unknown }) -> number } = step.totals or {}
            for total, measure in totals do
                if type(total) ~= "string" or type(measure) ~= "function" then
                    error(`{name} has totals that are not names mapped to functions`, 0)
                end
            end
            local loses: { [string]: boolean } = step.loses or {}
            for lost in loses do
                if totals[lost] == nil then
                    error(`{name} loses "{tostring(lost)}", which is not one of its totals`, 0)
                end
            end
        end
        if label ~= nil then
            labels[label] = true
        end
    end
    return list
end

return checkSteps
