-- The merge of two requests of a lane: every pair of kinds, and a kind no build declares.
local SessionTypes = require("./SessionTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local mergeSaveKinds = require("./mergeSaveKinds")

-- From the least urgent to the most.
local KINDS: { SessionTypes.SaveKind } = { "renew", "save", "teleport", "release" }

return function(spec: SpecTypes.Spec)
    spec.test("the more urgent of two requests is kept, whichever came first", function(expect)
        for low = 1, #KINDS do
            for high = low, #KINDS do
                local lower: SessionTypes.SaveKind, higher: SessionTypes.SaveKind = KINDS[low], KINDS[high]
                expect.equal(mergeSaveKinds(lower, higher), higher, `{lower} then {higher}`)
                expect.equal(mergeSaveKinds(higher, lower), higher, `{higher} then {lower}`)
            end
        end
    end)

    spec.test("a kind outside the union raises instead of passing for a save", function(expect)
        -- What a build that adds a kind and forgets this match would send: the analysis refuses it,
        -- so the spec has to step outside the type to reach the run-time guard.
        local undeclared: SessionTypes.SaveKind = ("flush" :: unknown) :: SessionTypes.SaveKind
        local renew: SessionTypes.SaveKind = "renew"
        local ok, problem = pcall(function()
            mergeSaveKinds(renew, undeclared)
        end)
        expect.equal(ok, false)
        expect.truthy(string.find(tostring(problem), "no case for the value flush", 1, true) ~= nil, tostring(problem))
    end)
end
