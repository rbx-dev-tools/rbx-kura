-- What the double run does with a difference between its two runs (requirement A11, design 20.1):
-- in Studio and under the test world it raises, naming the function and the first path that
-- differs, so the game's own test or play session stops at the defect; on a live server it is
-- reported and the first run's value is kept.
local SessionTypes = require("../session/SessionTypes")

local function reportImpure(context: SessionTypes.Context, label: string, difference: string)
    local message = `{label} is not pure: two runs on the same input differ in {difference} (A11)`
    if context.environment ~= "live" then
        error(message, 0)
    end
    context.raise(message)
end

return reportImpure
