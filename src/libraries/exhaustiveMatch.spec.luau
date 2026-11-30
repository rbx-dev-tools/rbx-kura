local SpecTypes = require("../../bench/spec/SpecTypes")
local exhaustiveMatch = require("./exhaustiveMatch")

type Answer = "yes" | "no"
type Shape = { kind: "circle", radius: number } | { kind: "square", side: number }

-- A match that a value outside its type, as a store or another build may hand over, gets past.
local function answer(value: Answer): number
    if value == "yes" then
        return 1
    elseif value == "no" then
        return 0
    end
    return exhaustiveMatch(value)
end

-- The same over a tagged union, closed on the tag.
local function area(shape: Shape): number
    if shape.kind == "circle" then
        return math.pi * shape.radius ^ 2
    elseif shape.kind == "square" then
        return shape.side ^ 2
    else
        return exhaustiveMatch(shape.kind)
    end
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

    spec.test("a match with a branch for every kind never reaches it", function(expect)
        expect.equal(area({ kind = "square", side = 3 }), 9)
        expect.near(area({ kind = "circle", radius = 1 }), math.pi, 1e-12)
    end)

    spec.test("a kind from outside the types raises, naming the kind", function(expect)
        -- The cast is the defect under test, as a decoded answer that was not checked would be.
        local stray: Shape = ({ kind = "triangle" } :: unknown) :: Shape
        local message = expect.fails(function()
            area(stray)
        end)
        expect.truthy(string.find(message, "triangle", 1, true), message)
    end)
end
