-- The request budget of the whole experience, shared by all its servers: per minute, reads
-- 300 + 40 x players and writes 300 + 20 x players. A request over it fails at once.
local DataStoreTypes = require("./DataStoreTypes")
local SimTypes = require("../sim/SimTypes")
local createTokenBucket = require("./createTokenBucket")

local function createExperienceBudget(
    scheduler: SimTypes.Scheduler,
    limits: DataStoreTypes.Limits,
    players: () -> number
): DataStoreTypes.ExperienceBudget
    local reads = createTokenBucket(scheduler, function(): number
        return limits.experienceBase + limits.experienceReadPerPlayer * players()
    end)
    local writes = createTokenBucket(scheduler, function(): number
        return limits.experienceBase + limits.experienceWritePerPlayer * players()
    end)

    return {
        take = function(cost: DataStoreTypes.Cost): string?
            if cost.read and reads.available() < 1 then
                return "read"
            end
            if cost.write and writes.available() < 1 then
                return "write"
            end
            if cost.read then
                reads.take(1)
            end
            if cost.write then
                writes.take(1)
            end
            return nil
        end,
        availableReads = reads.available,
        availableWrites = writes.available,
    }
end

return createExperienceBudget
