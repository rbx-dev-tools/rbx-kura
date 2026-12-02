-- The data stores of one run of the core suite: the player store and the world store the core
-- names by itself, the store of the marks, and the built-in decision store of the trade. They come out of the core's own naming function,
-- with the run id as the test run (requirement N3), so the cleanup deletes exactly what the tasks
-- wrote to.
local CoreRunFormat = require("../realcore/CoreRunFormat")
local NamingFormat = require("../../src/core/naming/NamingFormat")
local NamingTypes = require("../../src/core/naming/NamingTypes")
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local buildName = require("../../src/core/naming/buildName")

local function coreStoreNames(runId: string): { string }
    local context: NamingTypes.Context = {
        game = CoreRunFormat.GAME,
        environment = "test",
        dataVersion = CoreRunFormat.DATA_VERSION,
        testRun = runId,
    }
    local names: { string } = {}
    for _, kind in
        {
            NamingFormat.PLAYER_KIND,
            NamingFormat.WORLD_KIND,
            CoreRunFormat.SYNC_KIND,
            TransactionFormat.DECISION_KIND,
        }
    do
        table.insert(names, buildName(context, kind, nil, false).store)
    end
    return names
end

return coreStoreNames
