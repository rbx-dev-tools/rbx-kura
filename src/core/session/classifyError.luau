-- What the error of a data store call says about its write (design 8.1): "Failed" when the write
-- cannot have landed, "Unknown" for anything else. The codes are those of Roblox's "Error codes
-- and limits" page:
--
--   101 to 106   the key or the value is refused before the request is sent
--   301 to 306   the request was dropped: the throttle queue of the server is full
--
-- and a request refused by the limits of the experience never left either. Everything this table
-- does not know may have followed a commit: an internal error, a timeout, a text never seen.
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
    if string.find(message, "throttled by experience limits", 1, true) ~= nil then
        return "Failed"
    end
    return "Unknown"
end

return classifyError
