-- Requirement P1, watched at every committed write of the stores of players and worlds during a run: a write
-- that changes the owned data of a record comes from the server that held the record in the
-- value it replaced, and the epoch of a key never goes down. The zones are not owned data: other
-- servers may write them. Returns the list the breaches are added to.
local DataStoreTypes = require("../fakes/DataStoreTypes")
local TradeTypes = require("./TradeTypes")
local TransferFormat = require("../transfers/TransferFormat")
local WorldTypes = require("../sim/WorldTypes")
local readRecord = require("../../src/core/record/readRecord")
local stableEncode = require("../fakes/stableEncode")

type Last = { data: string, holder: string?, epoch: number }

local function watchOwners(world: WorldTypes.World): { TradeTypes.OwnerBreach }
    local breaches: { TradeTypes.OwnerBreach } = {}
    local last: { [string]: Last } = {}
    local jobs: { [string]: string } = {}
    world.watchCommits(function(commit: DataStoreTypes.Commit)
        if commit.store ~= TransferFormat.PLAYER_STORE and commit.store ~= TransferFormat.WORLD_STORE then
            return
        end
        local record = if commit.value ~= nil then readRecord(commit.value) else nil
        if record == nil then
            table.insert(
                breaches,
                { t = world.scheduler.now(), key = commit.key, detail = "the value written is not a record" }
            )
            return
        end
        for _, server in world.servers do
            jobs[server.name] = server.jobId
        end
        local job = jobs[commit.writer] or ""
        local data = stableEncode(record.data)
        local before = last[commit.key]
        if before ~= nil then
            local holder = before.holder
            local owned = holder ~= nil and string.sub(holder, 1, #job + 1) == job .. "#"
            if data ~= before.data and not owned then
                table.insert(breaches, {
                    t = world.scheduler.now(),
                    key = commit.key,
                    detail = `{commit.writer} changed the data of a record held by {holder or "nobody"}`,
                })
            end
            if record.meta.owner.epoch < before.epoch then
                table.insert(breaches, { t = world.scheduler.now(), key = commit.key, detail = "the epoch went down" })
            end
        end
        last[commit.key] = { data = data, holder = record.meta.owner.sessionId, epoch = record.meta.owner.epoch }
    end)
    return breaches
end

return watchOwners
