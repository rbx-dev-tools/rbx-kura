-- The inverse of `buildSessionId`: the job id of the server and the number of the load, or nil.
local NamingFormat = require("./NamingFormat")

local function parseSessionId(sessionId: string): (string?, number?)
    local at: number? = nil
    local from = 1
    while true do
        local found = string.find(sessionId, NamingFormat.SESSION_SEPARATOR, from, true)
        if found == nil then
            break
        end
        at = found
        from = found + 1
    end
    if at == nil or at == 1 then
        return nil, nil
    end
    local digits = string.sub(sessionId, at + 1)
    local load = tonumber(digits)
    if load == nil or string.match(digits, "^%d+$") == nil then
        return nil, nil
    end
    return string.sub(sessionId, 1, at - 1), load
end

return parseSessionId
