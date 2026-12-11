-- A writer id no other writer of the experience has (design 34.3): the job id of this server and
-- a number this copy of the library never gave before on that server. It names no player.
--
-- The count is kept per job id. A server has one, so on the platform this is one count, as
-- before; the bench runs many worlds one after another in one process, each with job ids of its
-- own, and a count shared between them made a run depend on the runs before it in the same
-- worker: the ids grew longer, the shared key's JSON with them, and seed 18 of `sharedBankCached`
-- breached after seed 17 and not alone.
local given: { [string]: number } = {}

local function newWriterId(jobId: string): string
    local count = (given[jobId] or 0) + 1
    given[jobId] = count
    return `{jobId}:{count}`
end

return newWriterId
