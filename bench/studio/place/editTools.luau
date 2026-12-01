--!nocheck
--!nolint
-- What the runner calls in the edit session of Studio, through `execute_luau`: the cleanup of a
-- run. The universe and place ids are set by the runner's own setup call, never written here.
local ServerStorage = game:GetService("ServerStorage")

local cleanupRun = require(ServerStorage.bench.studio.cleanupRun)
local robloxEngine = require(ServerStorage.bench.studio.place.robloxEngine)

return {
    cleanup = function(runId)
        return cleanupRun(robloxEngine(), runId)
    end,
}
