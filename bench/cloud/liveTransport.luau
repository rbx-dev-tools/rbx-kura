-- The real transport of the runner: `@lune/net`, `task.wait` and `os.clock`.
local CloudTypes = require("./CloudTypes")
local net = require("@lune/net")
local task = require("@lune/task")

local function liveTransport(): CloudTypes.Transport
    return {
        request = function(request: CloudTypes.Request): CloudTypes.Response
            local ok, response = pcall(net.request, {
                url = request.url,
                method = request.method,
                headers = request.headers,
                body = request.body,
            })
            if not ok then
                -- A connection that never opened reads as the other side failing, so it is tried again.
                return { ok = false, statusCode = 503, body = "the request could not be sent" }
            end
            return { ok = response.ok, statusCode = response.statusCode, body = response.body }
        end,
        wait = function(seconds: number)
            task.wait(seconds)
        end,
        clock = os.clock,
    }
end

return liveTransport
