-- `sharedBank` with the guild's key kept in each server's read cache longer than the real service
-- keeps it (4 s at most, measured): 6 to 12 s, past the 6 s between two writes of a server to a
-- shared key. A server's next write then often runs the shared transform on the value its last
-- write left in the cache while another server has written the key since, the path of
-- `UpdateAsync` the stories with the measured cache never reach (docs/bench.md, "Reuse of sert's
-- simulation", point 3). On the real service a server reaches it too, more seldom: a retry or a
-- read of the key within 4 s of its next write. Only the guild's store is changed: the records
-- and the counter keep the measured cache.
local ScenarioTypes = require("../ScenarioTypes")
local runSharedStory = require("../runSharedStory")

local CACHE_SECONDS = { min = 6, max = 12 }
local FAULT_CHANCE = 0.1

local scenario: ScenarioTypes.Scenario = {
    name = "sharedBankCached",
    summary = "sharedBank with the guild's key cached 6 to 12 s, past the time between two writes of a server: "
        .. "the shared transform runs on a stale cached value, and each answer must still be one a single copy gives.",
    proves = { "P6" },
    needs = { "shared" },
    lossless = false,
    run = function(stage)
        local layout = stage.adapter.shared
        if layout ~= nil then
            stage.world.cache.stores[layout.guild.store] = table.clone(CACHE_SECONDS)
        end
        runSharedStory(stage, { "deposit", "withdraw", "withdraw" }, FAULT_CHANCE)
    end,
}

return scenario
