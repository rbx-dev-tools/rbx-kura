-- Records, at the instant it happens, every record taken from a holder that was still serving it
-- (requirement P3): the lock in the key passes from one server to another by a write the holder
-- did not make, while the holder runs and its game still lets value leave that profile. The
-- history alone cannot tell, since it does not know what a session would have answered then.
--
-- Only for a library that keeps the lock in the key. A frozen or stopped holder is not live, and a
-- tool is not a taker.
local AdapterTypes = require("../adapters/AdapterTypes")
local DataStoreTypes = require("../fakes/DataStoreTypes")
local GameTypes = require("../game/GameTypes")
local SimFormat = require("../sim/SimFormat")
local WorldTypes = require("../sim/WorldTypes")

local function watchTakeovers(world: WorldTypes.World, platform: GameTypes.Platform, adapter: AdapterTypes.Adapter)
    -- The server holding each key, by key.
    local holders: { [string]: string } = {}

    local function serverOfJob(jobId: string?): string?
        for _, server in world.servers do
            if server.jobId == jobId then
                return server.name
            end
        end
        return nil
    end

    world.watchCommits(function(commit: DataStoreTypes.Commit)
        if commit.store ~= adapter.store or not adapter.locksInKey then
            return
        end
        local user = adapter.userOf(commit.key)
        local now = serverOfJob(adapter.readStored(commit.value).holder)
        local before = holders[commit.key]
        if now ~= nil then
            holders[commit.key] = now
        else
            holders[commit.key] = nil
        end
        if before == nil or before == now or before == commit.writer or user == nil then
            return
        end
        local holder = world.findServer(before)
        if
            commit.writer ~= SimFormat.TOOLS_OWNER
            and holder ~= nil
            and holder.status() == "running"
            and platform.gameOf(before).isServing(user)
        then
            world.history.record({ kind = "takenFromLive", server = before, user = user, detail = commit.writer })
        end
    end)
end

return watchTakeovers
