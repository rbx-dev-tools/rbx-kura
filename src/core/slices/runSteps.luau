-- Runs, on a value of a slice, the migration steps above the version it is stored at, in their
-- order (requirement S2, design 30.3): from step `from + 1` to the last. The caller gives a copy: a
-- step may change what it is given. Each runs through the yield check (A12). Returns the migrated
-- value and how many steps ran, then why the chain stopped, if it did, and whether it stopped on a
-- yield.
--
-- A step that declares a validator has its output checked before the next step runs (S5), so a
-- step that produces a wrong shape is named, not the one that later chokes on it. The steps before
-- it that declare none are named too: the first validator that refuses checks their work as well.
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local failureVerb = require("../../libraries/failureVerb")
local stepName = require("./stepName")

local function runSteps(
    entry: SliceTypes.Entry,
    value: unknown,
    from: number,
    detectYields: boolean
): (unknown, number, string?, boolean)
    local unchecked: { string } = {}
    local current = value
    local ran = 0
    for version = from + 1, #entry.migrations do
        local step = entry.migrations[version]
        local name = stepName(entry.key, version, step.label)
        local up = step.up
        if up == nil then
            -- Refused at declaration (declareSlice): a move, which takes the place of `up`, is not
            -- built yet.
            return nil, ran, `{name} has no up function`, false
        end
        local failure, migrated = callGame(detectYields, up, current)
        if failure ~= nil then
            return nil, ran, `{name}: {failure.traceback}`, failure.kind == "Yielded"
        end
        current = migrated
        ran += 1
        local validate = step.validate
        if validate == nil then
            table.insert(unchecked, `step {version}`)
        else
            local refused, passed = callGame(detectYields, validate, current)
            if refused ~= nil or passed ~= true then
                local before = if #unchecked > 0
                    then ` (it also checks the steps before it with no validator: {table.concat(unchecked, ", ")})`
                    else ""
                local raised = if refused ~= nil
                    then `: its validator {failureVerb(refused.kind)} {refused.traceback}`
                    else ""
                return nil,
                    ran,
                    `{name} produced a value its validator refuses{before}{raised}`,
                    refused ~= nil and refused.kind == "Yielded"
            end
            table.clear(unchecked)
        end
    end
    return current, ran, nil, false
end

return runSteps
