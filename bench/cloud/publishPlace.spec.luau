local CloudTypes = require("./CloudTypes")
local SpecTypes = require("../spec/SpecTypes")
local createFakeTransport = require("./createFakeTransport")
local publishPlace = require("./publishPlace")

local CREDENTIALS: CloudTypes.Credentials = { key = "made-up-key", universeId = "1234567890", placeId = "9876543210" }

return function(spec: SpecTypes.Spec)
    spec.test("the place file is saved as a version, not published", function(expect)
        local fake = createFakeTransport(function()
            return { ok = true, statusCode = 200, body = '{"versionNumber":42}' }
        end)
        local version, problem = publishPlace(fake.transport, CREDENTIALS, "place bytes")
        expect.equal(version, "42")
        expect.equal(problem, nil)

        local request = fake.requests[1]
        expect.equal(
            request.url,
            "https://apis.roblox.com/universes/v1/1234567890/places/9876543210/versions?versionType=Saved"
        )
        expect.equal(request.method, "POST")
        expect.equal(request.body, "place bytes")
        expect.equal(request.headers["Content-Type"], "application/octet-stream")
        expect.equal(request.headers["x-api-key"], "made-up-key")
    end)

    spec.test("a refusal or an answer with no version gives the reason", function(expect)
        local refused = createFakeTransport(function()
            return { ok = false, statusCode = 401, body = "invalid key" }
        end)
        local version, problem = publishPlace(refused.transport, CREDENTIALS, "place bytes")
        expect.equal(version, nil)
        expect.equal(problem, "saving the place was refused: HTTP 401 invalid key")

        local odd = createFakeTransport(function()
            return { ok = true, statusCode = 200, body = "{}" }
        end)
        expect.equal((publishPlace(odd.transport, CREDENTIALS, "place bytes")), nil)
    end)

    spec.test("a failure of Open Cloud's side is tried again", function(expect)
        local fake = createFakeTransport(function(_request, count)
            if count < 3 then
                return { ok = false, statusCode = 503, body = "unavailable" }
            end
            return { ok = true, statusCode = 200, body = '{"versionNumber":"43"}' }
        end)
        expect.equal((publishPlace(fake.transport, CREDENTIALS, "place bytes")), "43")
        expect.equal(#fake.requests, 3)
    end)
end
