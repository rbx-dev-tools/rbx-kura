local SpecTypes = require("../../bench/spec/SpecTypes")
local bufferOf = require("../../bench/spec/bufferOf")
local containsBuffer = require("./containsBuffer")
local deepFreeze = require("./deepFreeze")

return function(spec: SpecTypes.Spec)
    spec.test("a buffer is found at any depth, and only a buffer", function(expect)
        expect.equal(containsBuffer(bufferOf(1)), true)
        expect.equal(containsBuffer({ a = { b = { bufferOf(1) } } }), true)
        local mixed: { unknown } = { "bytes", 3, true }
        expect.equal(containsBuffer({ a = { b = mixed } }), false)
        expect.equal(containsBuffer("a string"), false)
    end)

    spec.test("a value that contains itself ends the walk", function(expect)
        local cycle: { [string]: unknown } = {}
        cycle.self = cycle
        expect.equal(containsBuffer(cycle), false)
        cycle.blob = bufferOf(1)
        expect.equal(containsBuffer(cycle), true)
        local shared = { bufferOf(2) }
        expect.equal(containsBuffer({ a = shared, b = shared }), true, "a table seen twice")
    end)

    spec.test("a frozen value still lets its buffer be changed in place", function(expect)
        -- Why the core keeps buffers out of live values: deepFreeze cannot reach into a buffer.
        local value = { blob = bufferOf(1, 2, 3) }
        deepFreeze(value)
        expect.truthy(table.isfrozen(value), "the table is frozen")
        buffer.writeu8(value.blob, 0, 99)
        expect.equal(buffer.readu8(value.blob, 0), 99, "the buffer inside is not")
    end)
end
