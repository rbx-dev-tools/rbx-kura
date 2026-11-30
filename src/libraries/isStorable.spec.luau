-- What a data store accepts (isStorable): buffers in particular, and the option that refuses them.
local SpecTypes = require("../../bench/spec/SpecTypes")
local isStorable = require("./isStorable")

local function bytes(...: number): buffer
    local values = { ... }
    local made = buffer.create(#values)
    for index, value in values do
        buffer.writeu8(made, index - 1, value)
    end
    return made
end

return function(spec: SpecTypes.Spec)
    spec.test("a buffer is storable, alone or inside a table, unless buffers are refused", function(expect)
        expect.equal(isStorable(bytes(1, 2, 3)), true)
        expect.equal(isStorable({ blob = bytes(1), name = "a" }), true)
        expect.equal(isStorable({ bytes(1), bytes(2) }), true)
        expect.equal(isStorable(buffer.create(0)), true, "an empty buffer")
        local ok, problem = isStorable({ blob = bytes(1) }, { refuseBuffers = true })
        expect.equal(ok, false)
        expect.truthy(problem and string.find(problem, "buffer", 1, true), "the reason names the buffer")
        expect.equal(isStorable({ name = "a" }, { refuseBuffers = true }), true, "nothing else changes")
        expect.equal(isStorable({ n = 0 / 0 }), false, "NaN is still refused")
        expect.equal(isStorable({ f = print }), false, "a function is still refused")
    end)
end
