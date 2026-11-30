local SpecTypes = require("../spec/SpecTypes")
local createRunId = require("./createRunId")
local storeName = require("../conformance/real/storeName")

local function hex(): string
    return "0a1b2c3d"
end

return function(spec: SpecTypes.Spec)
    spec.test("on GitHub Actions the run id is the run and its attempt", function(expect)
        local env: { [string]: string? } = { GITHUB_RUN_ID = "12345678901", GITHUB_RUN_ATTEMPT = "2" }
        expect.equal(createRunId(env, hex), "gh-12345678901-2")
        expect.equal(createRunId(env, hex), createRunId(env, hex), "the same in a later step of the job")
        expect.equal(createRunId({ GITHUB_RUN_ID = "12345678901" }, hex), "gh-12345678901-1")
    end)

    spec.test("anywhere else it is drawn at random", function(expect)
        expect.equal(createRunId({}, hex), "local-0a1b2c3d")
        expect.equal(createRunId({ GITHUB_RUN_ID = "not a number" }, hex), "local-0a1b2c3d")
    end)

    spec.test("every run id makes a store name", function(expect)
        local long: { [string]: string? } = { GITHUB_RUN_ID = "12345678901234", GITHUB_RUN_ATTEMPT = "12" }
        for _, env in { {}, long } do
            expect.truthy(#storeName(createRunId(env, hex), "probes") <= 50)
        end
    end)
end
