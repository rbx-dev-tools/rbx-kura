-- The failure of a run that threw: the reason `abandonRun` raised, read field by field, or the
-- error of the bench itself as text.
local SweepTypes = require("./SweepTypes")
local asTable = require("../../src/libraries/asTable")

local function failureOfRun(scenario: string, seed: number, problem: unknown): SweepTypes.RunFailure
    local fields = asTable(problem)
    if fields ~= nil then
        local kind = fields.kind
        local seconds, megabytes, virtualSeconds = fields.seconds, fields.megabytes, fields.virtualSeconds
        if kind == "timeLimit" and type(seconds) == "number" then
            return { kind = "timeLimit", scenario = scenario, seed = seed, seconds = seconds }
        elseif kind == "heapLimit" and type(megabytes) == "number" then
            return { kind = "heapLimit", scenario = scenario, seed = seed, megabytes = megabytes }
        elseif kind == "notAtRest" and type(virtualSeconds) == "number" then
            return { kind = "notAtRest", scenario = scenario, seed = seed, virtualSeconds = virtualSeconds }
        end
    end
    return { kind = "runError", scenario = scenario, seed = seed, message = tostring(problem) }
end

return failureOfRun
