-- Whose limit the error of a data store call names, when it is a throttle code (requirement E3):
-- the server's or the experience's, or nil for any other error. The names and texts are those of
-- Roblox's "Error codes and limits" page (requirements, section 0):
--
--   301 to 306                   "<Call> request dropped. Request was throttled but queue was full."
--   <Type>GameServerThrottled    "<Type> request was throttled by game server limits or the
--                                request queue was full."
--   <Type>ExperienceThrottled    "<Type> request was throttled by experience limits."
--
-- The name of a code and its text are both looked for, since which of the two an error raised in
-- a game server carries is not measured yet. A dropped request is known by its words too
-- ("request dropped", "queue was full", as roworld matches them), wherever they stand in the
-- message, in case the engine puts something before the code or words it differently.
--
-- One more text, reported by a production game (roworld, credited in requirements section 0) and
-- not measured by us: `DataStoreService: TooManyRequests: Too many requests, try again later.`,
-- about 9,000 a day at busy times. It is a throttle of the experience's level for the wait: the
-- server's own limits have their own codes above, so a request refused this way went past them
-- and was turned back by the service, whose limits every server of the experience shares. The
-- longer wait with more jitter keeps many servers from retrying together, which is when the game
-- saw it. Whether such a request ever landed is not known: `classifyError` keeps it "Unknown".
local BudgetTypes = require("./BudgetTypes")

local function has(message: string, text: string): boolean
    return string.find(message, text, 1, true) ~= nil
end

local function classifyThrottle(message: string): BudgetTypes.ThrottleLevel?
    if has(message, "ExperienceThrottled") or has(message, "throttled by experience limits") then
        return "experience"
    elseif has(message, "TooManyRequests") then
        return "experience"
    elseif has(message, "GameServerThrottled") or has(message, "throttled by game server limits") then
        return "server"
    elseif has(message, "request dropped") or has(message, "queue was full") then
        return "server"
    end
    local code = tonumber(string.match(message, "^(%d+):"))
    if code ~= nil and code >= 301 and code <= 306 then
        return "server"
    end
    return nil
end

return classifyThrottle
