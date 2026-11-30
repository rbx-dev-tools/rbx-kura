-- Failed means "cannot have landed"; everything else is unknown (design 8.1).
local SpecTypes = require("../../../bench/spec/SpecTypes")
local classifyError = require("./classifyError")

return function(spec: SpecTypes.Spec)
    spec.test("a refusal made before the request left is Failed", function(expect)
        local dropped = "304: UpdateAsync request dropped. Request was throttled, but throttled request queue was full."
        expect.equal(classifyError(dropped), "Failed")
        expect.equal(classifyError("105: Serialized value exceeds the size limit of a key"), "Failed")
        expect.equal(classifyError("104: Cannot store Dictionary in data store."), "Failed")
        expect.equal(classifyError("UpdateAsync: write request was throttled by experience limits."), "Failed")
    end)

    spec.test("anything that may follow a commit is Unknown", function(expect)
        local rejected = "502: API Services rejected request with error. HTTP 500 (Internal Server Error)"
        expect.equal(classifyError(rejected), "Unknown")
        expect.equal(classifyError("503: Service Unavailable"), "Unknown")
        expect.equal(classifyError("a text this table has never seen"), "Unknown")
        expect.equal(classifyError(""), "Unknown")
    end)
end
