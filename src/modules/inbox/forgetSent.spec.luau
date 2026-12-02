local SpecTypes = require("../../../bench/spec/SpecTypes")
local forgetSent = require("./forgetSent")

return function(spec: SpecTypes.Spec)
    spec.test("under the bound nothing is forgotten", function(expect)
        local sent = { a = 3, b = 1 }
        local kept, floor = forgetSent(sent, {}, 0, 2)
        expect.equal(kept, { a = 3, b = 1 })
        expect.equal(floor, 0)
    end)

    spec.test("past the bound the oldest idle targets go, and the floor rises to them", function(expect)
        local sent = { a = 30, b = 10, c = 20, d = 40 }
        local kept, floor = forgetSent(sent, {}, 5, 2)
        expect.equal(kept, { a = 30, d = 40 })
        expect.equal(floor, 20)
        expect.equal(sent, { a = 30, b = 10, c = 20, d = 40 }, "the given table is not changed")
    end)

    spec.test("a target the outbox still holds an entry for is never forgotten", function(expect)
        local kept, floor = forgetSent({ a = 30, b = 10, c = 20 }, { b = true, c = true }, 0, 1)
        expect.equal(kept, { b = 10, c = 20 }, "over the bound rather than forget a pair on its way")
        expect.equal(floor, 30)
    end)

    spec.test("a tie is broken by the name, so every server forgets the same one", function(expect)
        local kept = forgetSent({ b = 10, a = 10, c = 50 }, {}, 0, 2)
        expect.equal(kept, { b = 10, c = 50 })
    end)
end
