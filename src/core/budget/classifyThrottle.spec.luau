-- The throttle codes by their real names and texts (requirements section 0), never the fake's.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local classifyThrottle = require("./classifyThrottle")

return function(spec: SpecTypes.Spec)
    spec.test("a code of the experience is told from a code of the server", function(expect)
        expect.equal(classifyThrottle("StandardWrite request was throttled by experience limits."), "experience")
        expect.equal(classifyThrottle("StandardWriteExperienceThrottled"), "experience")
        expect.equal(classifyThrottle("OrderedReadExperienceThrottled: too many requests"), "experience")
        local server = "StandardRead request was throttled by game server limits or the request queue was full."
        expect.equal(classifyThrottle(server), "server")
        expect.equal(classifyThrottle("StandardWriteGameServerThrottled"), "server")
    end)

    spec.test("a request dropped from a full queue is a code of the server", function(expect)
        local dropped = "304: UpdateAsync request dropped. Request was throttled but queue was full."
        expect.equal(classifyThrottle(dropped), "server")
        expect.equal(
            classifyThrottle("301: GetAsync request dropped. Request was throttled but queue was full."),
            "server"
        )
    end)

    spec.test("TooManyRequests, as a production game logged it, waits as a code of the experience", function(expect)
        -- Reported by roworld (requirements section 0), not measured by us: the service turned
        -- the request back past the server's own limits, so the wait is the longer one.
        local logged = "DataStoreService: TooManyRequests: Too many requests, try again later. API: GetAsync"
        expect.equal(classifyThrottle(logged), "experience")
        expect.equal(classifyThrottle("TooManyRequests"), "experience")
    end)

    spec.test("a dropped request is a code of the server wherever its words stand", function(expect)
        local prefixed = "DataStoreService: 301: GetAsync request dropped. Request was throttled but queue was full."
        expect.equal(classifyThrottle(prefixed), "server")
        expect.equal(classifyThrottle("GetAsync request dropped."), "server")
        expect.equal(classifyThrottle("the throttled request queue was full"), "server")
    end)

    spec.test("any other error is no throttle code", function(expect)
        expect.equal(classifyThrottle("502: API Services rejected the request with error 500."), nil)
        expect.equal(classifyThrottle("105: Serialized value exceeds 4MB limit."), nil)
        expect.equal(classifyThrottle(""), nil)
    end)
end
