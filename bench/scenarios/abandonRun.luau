-- Abandons a run: raises the reason, a `RunAbandoned` table that reads as a sentence when turned
-- into text (an error printed by hand, a failure in a spec), and that a sweep reads field by field
-- (`failureOfRun`) instead of searching the sentence.
local ScenarioTypes = require("./ScenarioTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

local function abandonRun(reason: ScenarioTypes.RunAbandoned): never
    local what: string
    if reason.kind == "timeLimit" then
        what = `abandoned after {math.floor(reason.seconds)} s of real time`
    elseif reason.kind == "heapLimit" then
        what = `abandoned at {math.floor(reason.megabytes)} MB of heap`
    elseif reason.kind == "notAtRest" then
        what = `the run did not come to rest in {reason.virtualSeconds} virtual seconds`
    else
        return exhaustiveMatch(reason.kind)
    end
    local text = `scenario {reason.scenario}, seed {reason.seed}: {what}`
    error(
        setmetatable(table.clone(reason), {
            __tostring = function(): string
                return text
            end,
        }),
        0
    )
end

return abandonRun
