-- What the error of a data store call says about its write (design 8.1): "Failed" when the write
-- cannot have landed, "Unknown" for anything else. The codes are those of Roblox's "Error codes
-- and limits" page:
--
--   101 to 106   the key or the value is refused before the request is sent
--   301 to 306   the request was dropped: the throttle queue of the server is full
--
-- Everything this table does not know may have followed a commit: an internal error, a timeout, a
-- text never seen. The throttle codes of the newer limits, `<Type>GameServerThrottled` and
-- `<Type>ExperienceThrottled`, have no number and are not in the table: they stay "Unknown" until
-- a run on the real service shows that a request refused with one never landed (requirement E1,
-- section 0). What they change is how long the retry waits (`classifyThrottle`). The same holds
-- for `TooManyRequests`, which a production game logged (section 0): a throttle for the wait, and
-- nothing known of whether its write landed.
local FAILED_CODES: { [number]: boolean } = {
    [101] = true,
    [102] = true,
    [103] = true,
    [104] = true,
    [105] = true,
    [106] = true,
    [301] = true,
    [302] = true,
    [303] = true,
    [304] = true,
    [305] = true,
    [306] = true,
}

local function classifyError(message: string): "Failed" | "Unknown"
    local code = tonumber(string.match(message, "^(%d+):"))
    if code ~= nil and FAILED_CODES[code] then
        return "Failed"
    end
    return "Unknown"
end

return classifyError
