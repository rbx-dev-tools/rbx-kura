local SpecTypes = require("../spec/SpecTypes")
local createPrng = require("./createPrng")

return function(spec: SpecTypes.Spec)
    spec.test("the same seed gives the same sequence", function(expect)
        local a, b = createPrng(42), createPrng(42)
        for _ = 1, 100 do
            expect.equal(a.next(), b.next())
        end
    end)

    spec.test("another seed or another stream gives another sequence", function(expect)
        local base, otherSeed, otherStream = createPrng(42), createPrng(43), createPrng(42, 1)
        local first = base.next()
        expect.truthy(first ~= otherSeed.next(), "seed 43")
        expect.truthy(first ~= otherStream.next(), "stream 1")
    end)

    spec.test("integers stay in their bounds and cover them", function(expect)
        local random = createPrng(7)
        local seen: { [number]: boolean } = {}
        for _ = 1, 500 do
            local value = random.integer(3, 6)
            expect.truthy(value >= 3 and value <= 6 and value % 1 == 0, "bounds")
            seen[value] = true
        end
        expect.truthy(seen[3] and seen[4] and seen[5] and seen[6], "coverage")
    end)

    spec.test("numbers are in [0, 1) and roughly uniform", function(expect)
        local random = createPrng(99)
        local total = 0
        for _ = 1, 10000 do
            local value = random.next()
            expect.truthy(value >= 0 and value < 1, "range")
            total += value
        end
        expect.near(total / 10000, 0.5, 0.02, "mean")
    end)
end
