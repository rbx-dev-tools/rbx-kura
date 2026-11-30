-- The id of one session: "<jobId>#<n>", with n counting the loads of this server. A job id is
-- never reused and n only grows, so no two sessions ever share an id (design 7.2).
local NamingFormat = require("./NamingFormat")

local function buildSessionId(jobId: string, load: number): string
    return jobId .. NamingFormat.SESSION_SEPARATOR .. string.format("%d", load)
end

return buildSessionId
