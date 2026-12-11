-- How many injections a run's history recorded: the events of kind `injection` a story writes
-- when what it aimed at a step happens. An explored case with none is a step the run never reached.
local SimTypes = require("../sim/SimTypes")

local function countInjections(history: SimTypes.History): number
    local count = 0
    for _, event in history.events do
        if event.kind == "injection" then
            count += 1
        end
    end
    return count
end

return countInjections
