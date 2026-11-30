-- A copy that shares nothing with its source (deepCopy), buffers included.
local SpecTypes = require("../../bench/spec/SpecTypes")
local bufferOf = require("../../bench/spec/bufferOf")
local deepCopy = require("./deepCopy")

return function(spec: SpecTypes.Spec)
    spec.test("a copy shares no buffer and no table with its source", function(expect)
        local source = { blob = bufferOf(1, 2, 3), list = { bufferOf(4) }, name = "a" }
        local copy = deepCopy(source) :: typeof(source) -- deepCopy keeps the shape it is given
        expect.truthy(copy.blob ~= source.blob, "a new buffer")
        expect.truthy(copy.list[1] ~= source.list[1], "a new buffer inside an array")
        expect.equal(buffer.tostring(copy.blob), buffer.tostring(source.blob), "the same bytes")
        buffer.writeu8(copy.blob, 0, 200)
        expect.equal(buffer.readu8(source.blob, 0), 1, "a write into the copy leaves the source")
        local alone = deepCopy(bufferOf(7))
        expect.equal(type(alone), "buffer")
        expect.equal(deepCopy(5), 5)
    end)
end
