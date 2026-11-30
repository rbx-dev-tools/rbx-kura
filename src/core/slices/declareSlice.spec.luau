-- Declaring a slice (requirement A2), the validator inferred from its default, and the checks a
-- new value goes through (E7).
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local checkSlice = require("./checkSlice")
local declareSlice = require("./declareSlice")
local encodeSlices = require("./encodeSlices")
local fillFromDefault = require("./fillFromDefault")
local inferValidator = require("./inferValidator")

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
        local validate = inferValidator({ balance = 0, name = "", tags = { "a" }, bag = {}, nested = { on = true } })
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
                    local point: { x: number, y: number } = value :: any -- the slice's own value
                    return `{point.x};{point.y}`
                end,
                decode = function(stored: unknown): unknown
                    local x, y = string.match(tostring(stored), "^(-?%d+);(-?%d+)$")
                    return { x = tonumber(x), y = tonumber(y) }
                end,
            },
        })
        local entry = registry.slices.position
        local encoded = encodeSlices(registry, { position = { x = 3, y = -4 } })
        expect.equal(encoded, { position = "3;-4" })
        local decode = entry.decode
        expect.equal(if decode then decode(encoded.position) else nil, { x = 3, y = -4 })
    end)

    spec.test("a slice keeps buffers unless it refuses them, and a filled default shares none", function(expect)
        local blob = buffer.create(4)
        local entry = declareSlice(empty(), { key = "blob", default = { data = blob } })
        expect.equal(entry.refuseBuffers, false)
        expect.equal((checkSlice(entry, { data = buffer.create(8) })), nil)
        expect.equal((checkSlice(entry, { data = "text" })), "Invalid", "the validator wants a buffer")
        local filled = fillFromDefault({}, { data = blob }) :: { data: buffer } -- the default's shape
        expect.truthy(filled.data ~= blob, "each profile gets its own buffer, not the default's")
        expect.equal(buffer.len(filled.data), 4)
        local strict = declareSlice(empty(), { key = "notes", default = { text = "" }, refuseBuffers = true })
        expect.equal((checkSlice(strict, { text = "", blob = buffer.create(1) })), "Invalid")
        expect.fails(function()
            declareSlice(empty(), { key = "refused", default = { data = blob }, refuseBuffers = true })
        end, "a default that holds a refused buffer")
    end)
end
