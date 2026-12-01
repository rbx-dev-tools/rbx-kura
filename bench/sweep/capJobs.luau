-- The workers a sweep may start so that each may reach the heap limit of its run at once: no more
-- than the free memory of the host holds, at least one. Unchanged when the free memory is unknown.
local function capJobs(jobs: number, runMB: number, freeMB: number?): number
    if freeMB == nil or runMB <= 0 then
        return jobs
    end
    return math.max(1, math.min(jobs, math.floor(freeMB / runMB)))
end

return capJobs
