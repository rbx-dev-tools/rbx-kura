local SpecTypes = require("../spec/SpecTypes")
local readCredentials = require("./readCredentials")

return function(spec: SpecTypes.Spec)
    spec.test("the key and the place come from the three variables", function(expect)
        local credentials, missing = readCredentials({
            ROBLOX_CI_API_KEY = "made-up-key",
            ROBLOX_CI_UNIVERSE_ID = "1234567890",
            ROBLOX_CI_PLACE_ID = "9876543210",
        })
        expect.equal(#missing, 0)
        expect.equal(credentials, { key = "made-up-key", universeId = "1234567890", placeId = "9876543210" })
    end)

    spec.test("what is missing is named, and nothing is returned", function(expect)
        local credentials, missing = readCredentials({ ROBLOX_CI_API_KEY = "", ROBLOX_CI_UNIVERSE_ID = "12x" })
        expect.equal(credentials, nil)
        expect.equal(missing, { "ROBLOX_CI_API_KEY", "ROBLOX_CI_UNIVERSE_ID", "ROBLOX_CI_PLACE_ID" })
    end)
end
