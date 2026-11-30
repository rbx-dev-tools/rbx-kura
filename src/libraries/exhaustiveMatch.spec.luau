local SpecTypes = require("../../bench/spec/SpecTypes")
local exhaustiveMatch = require("./exhaustiveMatch")

type Shape = { kind: "circle", radius: number } | { kind: "square", side: number }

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
    spec.test("a match with a branch for every kind never reaches it", function(expect)
        expect.equal(area({ kind = "square", side = 3 }), 9)
        expect.near(area({ kind = "circle", radius = 1 }), math.pi, 1e-12)
    end)

    spec.test("a kind from outside the types raises, naming the kind", function(expect)
        -- A value the types never saw, as a decoded answer that was not checked would be.
        local stray: any = { kind = "triangle" }
        local message = expect.fails(function()
            area(stray)
        end)
        expect.truthy(string.find(message, "triangle", 1, true), message)
    end)
end
