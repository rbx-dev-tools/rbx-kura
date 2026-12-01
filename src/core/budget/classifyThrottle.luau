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
-- a game server carries is not measured yet.
local BudgetTypes = require("./BudgetTypes")

local function has(message: string, text: string): boolean
    return string.find(message, text, 1, true) ~= nil
end

local function classifyThrottle(message: string): BudgetTypes.ThrottleLevel?
    if has(message, "ExperienceThrottled") or has(message, "throttled by experience limits") then
        return "experience"
    elseif has(message, "GameServerThrottled") or has(message, "throttled by game server limits") then
        return "server"
    end
    local code = tonumber(string.match(message, "^(%d+):"))
    if code ~= nil and code >= 301 and code <= 306 then
        return "server"
    end
    return nil
end

return classifyThrottle
