-- A server shuts down, as at a game update or a rollback, and its players among `first` to `last`
-- reconnect to another server within seconds. The shutdown runs PlayerRemoving for everyone and
-- then BindToClose, so the old server handles the departures itself.
local ScenarioTypes = require("./ScenarioTypes")
local SimFormat = require("../sim/SimFormat")

local function replaceServer(stage: ScenarioTypes.Stage, old: string, new: string, first: number, last: number)
    stage.world.scheduler.spawn(SimFormat.DIRECTOR_OWNER, stage.platform.gameOf(old).shutdown)
    for userId = first, last do
        if stage.platform.whereIs(userId) == old then
            stage.platform.leave(userId, true)
            stage.sleep(stage.random.range(0, 3))
            stage.platform.join(userId, new)
        end
    end
end

return replaceServer
