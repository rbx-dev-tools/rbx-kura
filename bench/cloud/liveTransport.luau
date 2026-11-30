-- The real transport of the runner: `@lune/net`, `task.wait` and `os.clock`.
local CloudTypes = require("./CloudTypes")
local net = require("@lune/net")
local task = require("@lune/task")

local function liveTransport(): CloudTypes.Transport
    return {
        request = function(request: CloudTypes.Request): CloudTypes.Response
            local ok, response = pcall(function(): net.FetchResponse
                -- Lune's header map also takes lists of strings, so to the new solver a map of
                -- strings is not one, and `table.clone` keeps the type: copied entry by entry.
                local headers: net.HttpHeaderMap = {}
                -- selene: allow(manual_table_clone)
                for name, value in request.headers do
                    headers[name] = value
                end
                local params: net.FetchParams = {
                    url = request.url,
                    method = request.method,
                    headers = headers,
                    body = request.body,
                }
                return net.request(params)
            end)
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
