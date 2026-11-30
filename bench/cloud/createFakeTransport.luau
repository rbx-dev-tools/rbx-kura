-- A transport for the specs: every request goes to `answer` and is kept, a wait moves a made-up
-- clock and nothing else.
local CloudTypes = require("./CloudTypes")

export type FakeTransport = {
    transport: CloudTypes.Transport,
    requests: { CloudTypes.Request },
    -- The seconds waited so far.
    waited: () -> number,
}

local function createFakeTransport(
    answer: (request: CloudTypes.Request, count: number) -> CloudTypes.Response
): FakeTransport
    local requests: { CloudTypes.Request } = {}
    local now = 0
    return {
        transport = {
            request = function(request: CloudTypes.Request): CloudTypes.Response
                table.insert(requests, request)
                return answer(request, #requests)
            end,
            wait = function(seconds: number)
                now += seconds
            end,
            clock = function(): number
                return now
            end,
        },
        requests = requests,
        waited = function(): number
            return now
        end,
    }
end

return createFakeTransport
