local SpecTypes = require("../../bench/spec/SpecTypes")
local exhaustiveMatch = require("./exhaustiveMatch")

type Answer = "yes" | "no"

-- A match that a value outside its type, as a store or another build may hand over, gets past.
local function answer(value: Answer): number
    if value == "yes" then
        return 1
    elseif value == "no" then
        return 0
    end
    return exhaustiveMatch(value)
end

return function(spec: SpecTypes.Spec)
    spec.test("a value no case handled raises, and names itself", function(expect)
        expect.equal(answer("yes"), 1)
        -- The cast is the defect under test: a value outside its declared type, which Luau would
        -- otherwise refuse to pass.
        local stray: Answer = ("maybe" :: unknown) :: Answer
        local ok, problem = pcall(answer, stray)
        expect.equal(ok, false, "raised")
        expect.truthy(string.find(tostring(problem), "maybe", 1, true) ~= nil, tostring(problem))
    end)
end
