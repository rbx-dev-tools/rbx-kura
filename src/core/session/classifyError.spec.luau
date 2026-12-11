-- Failed means "cannot have landed"; everything else is unknown (design 8.1). The texts are those
-- of Roblox's "Error codes and limits" page and of the runs on the real service (requirements,
-- section 0), never those of the bench's fake.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local classifyError = require("./classifyError")

return function(spec: SpecTypes.Spec)
    spec.test("a refusal made before the request left is Failed", function(expect)
        local dropped = "304: UpdateAsync request dropped. Request was throttled but queue was full."
        expect.equal(classifyError(dropped), "Failed")
        expect.equal(classifyError("105: Serialized value exceeds 4MB limit."), "Failed")
        local invalid = "104: Cannot store string in data store. Data stores can only accept valid UTF-8 characters."
        expect.equal(classifyError(invalid), "Failed")
        expect.equal(classifyError("102: Key name exceeds the 50 character limit."), "Failed")
    end)

    spec.test("anything that may follow a commit is Unknown", function(expect)
        local rejected = "502: API Services rejected the request with error HTTP 500 (Internal Server Error)."
        expect.equal(classifyError(rejected), "Unknown")
        expect.equal(classifyError("503: Service Unavailable"), "Unknown")
        expect.equal(classifyError("a text this table has never seen"), "Unknown")
        expect.equal(classifyError(""), "Unknown")
    end)

    spec.test("a throttle code of the newer limits is Unknown until a real run shows it never lands", function(expect)
        local experience = "StandardWrite request was throttled by experience limits."
        local server = "StandardWrite request was throttled by game server limits or the request queue was full."
        expect.equal(classifyError(experience), "Unknown")
        expect.equal(classifyError("StandardWriteExperienceThrottled"), "Unknown")
        expect.equal(classifyError(server), "Unknown")
        expect.equal(classifyError("StandardWriteGameServerThrottled"), "Unknown")
    end)

    spec.test("TooManyRequests stays Unknown: nothing shows the request never landed", function(expect)
        -- A text a production game logged (requirements section 0): a throttle for the wait of
        -- the retry (`classifyThrottle`), and no number, so no proof that nothing was written.
        local logged = "DataStoreService: TooManyRequests: Too many requests, try again later. API: GetAsync"
        expect.equal(classifyError(logged), "Unknown")
    end)
end
