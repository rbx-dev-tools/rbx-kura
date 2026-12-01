-- findDifference (design 20.1, 20.2): equal values give nil, and a difference is named by the
-- first path, the same at every run.
local SpecTypes = require("../../bench/spec/SpecTypes")
local findDifference = require("./findDifference")

return function(spec: SpecTypes.Spec)
    spec.test("equal values give nil, shared or not, NaN included", function(expect)
        local shared = { 1, 2 }
        expect.equal(findDifference({ a = shared, b = { c = "x" } }, { a = shared, b = { c = "x" } }), nil)
        expect.equal(findDifference(0 / 0, 0 / 0), nil)
        expect.equal(findDifference("same", "same"), nil)
    end)

    spec.test("a difference is named by its path", function(expect)
        expect.equal(findDifference(1, 2), "(root)")
        expect.equal(findDifference({ items = { { count = 1 } } }, { items = { { count = 2 } } }), "items[1].count")
        expect.equal(findDifference({ a = 1 }, { a = 1, b = 2 }), "b")
        expect.equal(findDifference({ ["two words"] = true }, {}), "[two words]")
        expect.equal(findDifference({ a = {} }, { a = 3 }), "a")
    end)

    spec.test("two equal datatypes are equal, though two objects", function(expect)
        local Vector3 = (require("@lune/roblox") :: any).Vector3 -- its typings declare no datatype
        expect.equal(findDifference({ spawn = Vector3.new(1, 2, 3) }, { spawn = Vector3.new(1, 2, 3) }), nil)
        expect.equal(findDifference({ spawn = Vector3.new(1, 2, 3) }, { spawn = Vector3.new(1, 2, 4) }), "spawn")
    end)

    spec.test("the two values found at the path come after it", function(expect)
        local path, here, there = findDifference({ spawn = { 1, 5 } }, { spawn = { 1, 5.5 } })
        expect.equal(path, "spawn[2]")
        expect.equal(here, 5)
        expect.equal(there, 5.5)
        local _, missing, given = findDifference({}, { b = 2 })
        expect.equal(missing, nil)
        expect.equal(given, 2)
    end)

    spec.test("the first path in sorted order is named, at every run", function(expect)
        local a = { z = 1, b = 1, [2] = 1 }
        local b = { z = 2, b = 2, [2] = 2 }
        for _ = 1, 5 do
            expect.equal(findDifference(a, b), "[2]")
        end
    end)

    spec.test("a value that contains itself ends the walk", function(expect)
        local a: { [string]: unknown } = {}
        a.self = a
        local b: { [string]: unknown } = {}
        b.self = b
        expect.equal(findDifference(a, b), nil)
    end)
end
