-- What a stored form may hold (requirement I6, design 22): each refusal with its path, and what a
-- data store writes, buffers included, accepted.
local SliceFormat = require("./SliceFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local validateSerialized = require("./validateSerialized")

-- A table nested `levels` deep, holding `true` at the bottom.
local function nested(levels: number): unknown
    local value: unknown = true
    for _ = 1, levels do
        value = { inner = value }
    end
    return value
end

return function(spec: SpecTypes.Spec)
    spec.test("what a data store writes and reads back is accepted", function(expect)
        expect.equal(validateSerialized(nil), nil)
        expect.equal(validateSerialized(true), nil)
        expect.equal(validateSerialized(-0.5), nil)
        expect.equal(validateSerialized("caf\u{E9} \u{1F600} and a NUL \0 inside"), nil)
        expect.equal(validateSerialized(buffer.fromstring("\xFF\x00 any bytes")), nil)
        expect.equal(validateSerialized({}), nil, "an empty table")
        local mixed: { unknown } = { 1, "two", { three = 3 } }
        expect.equal(validateSerialized(mixed), nil)
        expect.equal(validateSerialized({ items = { sword = { level = 3 } }, gold = 10 }), nil)
        expect.equal(validateSerialized(nested(SliceFormat.MAX_DEPTH)), nil, "as deep as allowed")
    end)

    spec.test("each refusal says what is wrong and where", function(expect)
        expect.equal(validateSerialized(0 / 0), "a number that is not finite")
        expect.equal(validateSerialized({ list = { 1, math.huge } }), "list[2]: a number that is not finite")
        expect.equal(validateSerialized({ notes = { "ok", "a\xFFz" } }), "notes[2]: a string that is not valid UTF-8")
        expect.equal(validateSerialized({ ["\xC3"] = 1 }), "a key that is not valid UTF-8")
        expect.equal(validateSerialized({ items = { [1] = "a", [3] = "c" } }), "items: an array with holes")
        expect.equal(validateSerialized({ [1] = "a", name = "b" }), "a table that mixes positions and string keys")
        expect.equal(validateSerialized({ [1.5] = "a" }), "an array with holes")
        expect.equal(validateSerialized({ [true] = 1 }), "a table indexed by a boolean")
        expect.equal(validateSerialized({ run = print }), "run: a function")
        local deep = validateSerialized(nested(SliceFormat.MAX_DEPTH + 1))
        expect.truthy(deep ~= nil and string.find(deep, `nested deeper than {SliceFormat.MAX_DEPTH}`, 1, true) ~= nil)
    end)

    spec.test("a table that contains itself is refused by its depth, not looped over", function(expect)
        local loop: { [string]: unknown } = {}
        loop.self = loop
        local problem = validateSerialized({ loop = loop })
        expect.truthy(problem ~= nil and string.find(problem, "nested deeper than", 1, true) ~= nil)
    end)
end
