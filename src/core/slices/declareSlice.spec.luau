-- Declaring a slice (requirement A2), the validator inferred from its default, and the checks a
-- new value goes through (E7).
local CodecTypes = require("../../modules/codecs/CodecTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local bytesCodec = require("../../modules/codecs/bytesCodec")
local checkSlice = require("./checkSlice")
local compactCodec = require("../../modules/codecs/compact/compactCodec")
local declareSlice = require("./declareSlice")
local encodeSlices = require("./encodeSlices")
local fillFromDefault = require("./fillFromDefault")
local inferValidator = require("./inferValidator")
local plainCodec = require("../../modules/codecs/compact/plainCodec")
local recordCodec = require("../../modules/codecs/recordCodec")

local function empty(): SliceTypes.Registry
    return { slices = {}, order = {} }
end

return function(spec: SpecTypes.Spec)
    spec.test("a key and a default are enough; a key is declared once", function(expect)
        local registry = empty()
        local entry = declareSlice(registry, { key = "coins", default = { balance = 0 } })
        expect.equal(entry.maxBytes, 262144)
        expect.equal(registry.order, { "coins" })
        expect.fails(function()
            declareSlice(registry, { key = "coins", default = { balance = 0 } })
        end, "the same key twice")
        expect.fails(function()
            declareSlice(registry, { key = "broken", default = { balance = 0 / 0 } })
        end, "a default a data store refuses")
    end)

    spec.test("the inferred validator follows the template, field by field", function(expect)
        local validate, explain =
            inferValidator({ balance = 0, name = "", tags = { "a" }, bag = {}, nested = { on = true } })
        local good = { balance = 5, name = "x", tags = { "b", "c" }, bag = { anything = 1 }, nested = { on = false } }
        expect.equal(validate(good), true)
        expect.equal(
            validate({ balance = 5, name = "x", tags = {}, bag = {}, nested = { on = true }, extra = 1 }),
            true
        )
        expect.equal(validate({ balance = "5", name = "x", tags = {}, bag = {}, nested = { on = true } }), false)
        expect.equal(validate({ balance = 5, name = "x", tags = { 1 }, bag = {}, nested = { on = true } }), false)
        expect.equal(validate({ balance = 5, name = "x", tags = {}, bag = {} }), false, "a missing field")
        expect.equal(validate(12), false)
        expect.equal(explain(12), "a table expected, got a number")
        local mixed: { unknown } = { "b", 1 }
        expect.equal(
            explain({ balance = 5, name = "x", tags = mixed, bag = {}, nested = { on = true } }),
            "tags[2]: a string expected, got a number"
        )
        expect.equal(
            explain({ balance = 5, name = "x", tags = {}, bag = {}, nested = {} }),
            "nested.on: a boolean expected, got nothing"
        )
        expect.equal(explain(good), nil)
    end)

    spec.test("missing fields are filled from the default, the others are kept", function(expect)
        local default = { balance = 0, nested = { on = true, level = 1 }, list = { 1 } }
        local stored = { balance = 9, nested = { on = false }, old = "kept" }
        expect.equal(
            fillFromDefault(stored, default),
            { balance = 9, nested = { on = false, level = 1 }, list = { 1 }, old = "kept" }
        )
        expect.equal(stored.nested, { on = false }, "the stored value is not changed")
    end)

    spec.test("a new value is refused when invalid, unstorable or too large", function(expect)
        local entry = declareSlice(empty(), { key = "notes", default = { text = "" }, maxBytes = 40 })
        expect.equal((checkSlice(entry, { text = "short" })), nil)
        expect.equal((checkSlice(entry, { text = 3 })), "Invalid")
        expect.equal((checkSlice(entry, { text = "x", weight = 0 / 0 })), "Invalid", "a data store refuses NaN")
        expect.equal((checkSlice(entry, { text = string.rep("x", 60) })), "TooLarge")
    end)

    spec.test("a codec round-trips, and the stored value is the encoded one", function(expect)
        local registry = empty()
        declareSlice(registry, {
            key = "position",
            default = { x = 0, y = 0 },
            codec = {
                encode = function(value: unknown): unknown
                    local point = value :: { x: number, y: number } -- the slice's own value: a codec is given it erased
                    return `{point.x};{point.y}`
                end,
                decode = function(stored: unknown): unknown
                    local x, y = string.match(tostring(stored), "^(-?%d+);(-?%d+)$")
                    return { x = tonumber(x), y = tonumber(y) }
                end,
            },
        })
        local entry = registry.slices.position
        local encoded = encodeSlices(registry, { position = { x = 3, y = -4 } }, {})
        expect.equal(encoded, { position = "3;-4" })
        local decode = entry.decode
        expect.equal(if decode then decode(encoded.position) else nil, { x = 3, y = -4 })
    end)

    spec.test("a live value holds no buffer; a codec stores bytes as one unless the slice refuses", function(expect)
        expect.fails(function()
            declareSlice(empty(), { key = "blob", default = { data = buffer.create(4) } })
        end, "a default that holds a buffer, which every profile would share and could change")
        local function anything(_: unknown): boolean
            return true
        end
        local plain = declareSlice(empty(), { key = "plain", default = { data = "" }, validate = anything })
        local reason, detail = checkSlice(plain, { data = buffer.create(8) })
        expect.equal(reason, "Invalid", "a buffer in the live value of a slice with no codec")
        expect.truthy(detail and string.find(detail, "live value", 1, true), detail)

        local default = { data = "" }
        local function declare(key: string, codec: CodecTypes.Codec<typeof(default)>, refuse: boolean?)
            -- T is erased for the registry, as createPlayerData does.
            local erased: SliceTypes.Definition =
                { key = key, default = default, codec = codec :: any, refuseBuffers = refuse, validate = anything }
            local registry = empty()
            return declareSlice(registry, erased), registry
        end
        local packed = declare("packed", compactCodec(plainCodec(default)))
        expect.equal((checkSlice(packed, { data = "x" })), nil)
        expect.equal((checkSlice(packed, { data = buffer.create(8) })), "Invalid", "even with a codec")
        local bytes, registry = declare("bytes", recordCodec(default, { data = bytesCodec }))
        expect.equal((checkSlice(bytes, { data = "\0\255 any bytes" })), nil, "bytes in a string")
        local stored = asTable(encodeSlices(registry, { bytes = { data = "\0\255" } }, {}).bytes)
        expect.equal(if stored then type(stored.data) else nil, "buffer", "stored as a buffer")
        expect.fails(function()
            declare("strict", recordCodec(default, { data = bytesCodec }), true)
        end, "a slice that refuses buffers stored, with a codec that stores one")
    end)

    spec.test("a value that contains itself is refused as Invalid, not by a stack overflow", function(expect)
        local function anything(_: unknown): boolean
            return true
        end
        local entry = declareSlice(empty(), { key = "loop", default = { next = {} }, validate = anything })
        local cycle: { [string]: unknown } = {}
        cycle.next = cycle
        local reason, detail = checkSlice(entry, cycle)
        expect.equal(reason, "Invalid")
        expect.truthy(detail and string.find(detail, "contains itself", 1, true), detail)
        local shared = { 1, 2 }
        expect.equal((checkSlice(entry, { next = { a = shared, b = shared } })), nil, "a table seen twice is no cycle")
    end)
end
