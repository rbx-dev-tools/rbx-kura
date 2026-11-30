local RealFormat = require("./RealFormat")
local SpecTypes = require("../../spec/SpecTypes")
local parseStoreName = require("./parseStoreName")
local storeName = require("./storeName")

return function(spec: SpecTypes.Spec)
    spec.test("a store name carries the run and the purpose, and reads back", function(expect)
        for _, runId in { "gh-1234567890-1", "local-0a1b2c3d" } do
            for _, purpose in RealFormat.PURPOSES do
                local name = storeName(runId, purpose)
                expect.truthy(#name <= 50, "a name Roblox accepts")
                local readRun, readPurpose = parseStoreName(name)
                expect.equal(readRun, runId, "run id")
                expect.equal(readPurpose, purpose, "purpose")
            end
        end
        expect.equal(storeName("gh-1234567890-1", "cases"), "rbxpd-ci_gh-1234567890-1_cases")
    end)

    spec.test("two runs never share a store", function(expect)
        expect.truthy(storeName("gh-1234567890-1", "cases") ~= storeName("gh-1234567890-2", "cases"))
        expect.truthy(storeName("gh-1234567890-1", "cases") ~= storeName("gh-1234567890-1", "probes"))
    end)

    spec.test("a run id or a purpose that would break the name is refused", function(expect)
        expect.fails(function()
            storeName("with_underscore", "cases")
        end, "an underscore")
        expect.fails(function()
            storeName("", "cases")
        end, "an empty run id")
        expect.fails(function()
            storeName("gh-1", "players")
        end, "an unknown purpose")
        expect.fails(function()
            storeName(string.rep("a", 40), "cases")
        end, "a name over 50 characters")
    end)

    spec.test("a name that is not a run's store reads as nil", function(expect)
        expect.equal((parseStoreName("PlayerData")), nil)
        expect.equal((parseStoreName("other_gh-1_cases")), nil)
        expect.equal((parseStoreName("rbxpd-ci_gh-1_players")), nil)
    end)
end
