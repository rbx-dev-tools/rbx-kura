-- A writer id no other writer of the experience has (design 34.3): the job id of this server and
-- a number this copy of the library never gave before. It names no player.
local given = 0

local function newWriterId(jobId: string): string
    given += 1
    return `{jobId}:{given}`
end

return newWriterId
