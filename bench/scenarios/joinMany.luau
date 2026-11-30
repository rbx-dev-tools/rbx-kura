-- Connects `count` players, numbered from `first`, to a server, and lets their loads finish.
local ScenarioTypes = require("./ScenarioTypes")

local function joinMany(stage: ScenarioTypes.Stage, server: string, first: number, count: number)
    for userId = first, first + count - 1 do
        stage.platform.join(userId, server)
    end
    stage.sleep(5)
end

return joinMany
