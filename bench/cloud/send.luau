-- Sends one request, and sends it again after a pause when Open Cloud answers that it is rate
-- limited (429) or, when `retryServerErrors` is set, that its own side failed (5xx). A request that
-- is not safe to repeat after a 5xx (creating a task) leaves the flag off.
local CloudFormat = require("./CloudFormat")
local CloudTypes = require("./CloudTypes")

local function send(
    transport: CloudTypes.Transport,
    request: CloudTypes.Request,
    retryServerErrors: boolean
): CloudTypes.Response
    local response = transport.request(request)
    for _ = 1, CloudFormat.RETRIES do
        local again = response.statusCode == 429 or (retryServerErrors and response.statusCode >= 500)
        if response.ok or not again then
            break
        end
        transport.wait(CloudFormat.RETRY_SECONDS)
        response = transport.request(request)
    end
    return response
end

return send
