-- A session id with the job id of its server replaced by its digest: "<digest>#<load>". Two
-- sessions of one server keep the same first part, and two servers never share it.
local NamingFormat = require("../../src/core/naming/NamingFormat")
local digestText = require("./digestText")
local parseSessionId = require("../../src/core/naming/parseSessionId")

local function maskSession(sessionId: string): string
    local jobId, load = parseSessionId(sessionId)
    if jobId == nil or load == nil then
        return digestText(sessionId)
    end
    return digestText(jobId) .. NamingFormat.SESSION_SEPARATOR .. string.format("%d", load)
end

return maskSession
