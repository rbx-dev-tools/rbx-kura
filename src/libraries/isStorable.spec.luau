-- What a data store accepts (isStorable): buffers and the option that refuses them, and the values
-- refused with the path to them: an array with a hole, an infinity, a NaN nested in tables.
local SpecTypes = require("../../bench/spec/SpecTypes")
local bufferOf = require("../../bench/spec/bufferOf")
local isStorable = require("./isStorable")

return function(spec: SpecTypes.Spec)
    spec.test("a buffer is storable, alone or inside a table, unless buffers are refused", function(expect)
        expect.equal(isStorable(bufferOf(1, 2, 3)), true)
        expect.equal(isStorable({ blob = bufferOf(1), name = "a" }), true)
        expect.equal(isStorable({ bufferOf(1), bufferOf(2) }), true)
        expect.equal(isStorable(buffer.create(0)), true, "an empty buffer")
        local ok, problem = isStorable({ blob = bufferOf(1) }, { refuseBuffers = true })
        expect.equal(ok, false)
        expect.truthy(problem and string.find(problem, "buffer", 1, true), "the reason names the buffer")
        expect.equal(isStorable({ name = "a" }, { refuseBuffers = true }), true, "nothing else changes")
        expect.equal(isStorable({ n = 0 / 0 }), false, "NaN is still refused")
        expect.equal(isStorable({ f = print }), false, "a function is still refused")
    end)

    spec.test("a hole, an infinity and a nested NaN are each refused with where they are", function(expect)
        -- The located reason of a refusal, or "stored" when the value is accepted.
        local function refusal(value: unknown): string
            local ok, problem = isStorable(value, { located = true })
            return if ok then "stored" else problem or "no reason"
        end
        local holes: { number? } = { 1, nil, 3 }
        expect.equal(refusal({ items = holes }), "items: an array with holes")
        local sparse: { [number]: string } = { [1] = "a", [5] = "e" }
        expect.equal(refusal({ log = sparse }), "log: an array with holes")
        expect.equal(refusal({ stats = { best = math.huge } }), "stats.best: a number that is not finite")
        expect.equal(refusal({ stats = { worst = -math.huge } }), "stats.worst: a number that is not finite")
        expect.equal(
            refusal({ runs = { { time = 3 }, { time = 0 / 0 } } }),
            "runs[2].time: a number that is not finite"
        )
        expect.equal(refusal(math.huge), "a number that is not finite", "at the root, no path")
        expect.equal(refusal({ runs = { { time = 3 } }, best = 1e308 }), "stored", "a large finite number is kept")
    end)
end
