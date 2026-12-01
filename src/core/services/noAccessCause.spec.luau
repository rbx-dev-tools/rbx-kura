-- Which errors of a data store call say Studio has no access (requirement A18): the texts measured
-- in section 0 of the requirements, the documented text of a place never published, and nothing
-- else.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local noAccessCause = require("./noAccessCause")

return function(spec: SpecTypes.Spec)
    spec.test("the measured texts of Studio API access off name their cause", function(expect)
        expect.equal(
            noAccessCause(
                "502: API Services rejected request with error. Error code: 7 Reason: Studio access to APIs is not allowed."
            ),
            "Studio API access is off"
        )
        expect.equal(
            noAccessCause("403: Cannot write to DataStore from studio if API access is not enabled."),
            "Studio API access is off"
        )
    end)

    spec.test("the documented text of a place never published names its cause", function(expect)
        expect.equal(
            noAccessCause("You must publish this place to the web to access DataStore."),
            "the place is not published"
        )
    end)

    spec.test("an outage, a throttle or any other error is not a lack of access", function(expect)
        expect.equal(
            noAccessCause("502: API Services rejected request with error. HTTP 500 (Internal Server Error)"),
            nil
        )
        expect.equal(
            noAccessCause(
                "DataStore request was added to queue. If request queue fills, further requests will be dropped."
            ),
            nil
        )
        expect.equal(noAccessCause("104: Cannot store Dictionary in data store."), nil)
        expect.equal(noAccessCause(""), nil)
    end)
end
