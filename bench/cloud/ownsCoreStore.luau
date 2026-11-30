-- Whether a data store belongs to the given run of the core suite: a name the core's naming
-- function built for the suite's game, in the test environment, with that run id as its test run.
-- Any other name is somebody else's and is never deleted.
local CoreRunFormat = require("../realcore/CoreRunFormat")
local parseName = require("../../src/core/naming/parseName")

local function ownsCoreStore(name: string, runId: string): boolean
    local context = parseName({ store = name, key = "" })
    return context ~= nil
        and context.game == CoreRunFormat.GAME
        and context.environment == "test"
        and context.testRun == runId
end

return ownsCoreStore
