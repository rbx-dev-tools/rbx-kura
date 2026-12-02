-- Declaring a slice (requirement A2), the validator inferred from its default, and the checks a
-- new value goes through (E7).
local KuraTypes = require("../../KuraTypes")
local SerializerTypes = require("../../modules/serializers/SerializerTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local bytesSerializer = require("../../modules/serializers/bytesSerializer")
local checkSlice = require("./checkSlice")
local compactSerializer = require("../../modules/serializers/compact/compactSerializer")
local declareSlice = require("./declareSlice")
local encodeSlices = require("./encodeSlices")
local fillFromDefault = require("./fillFromDefault")
local inferValidator = require("./inferValidator")
local plainSerializer = require("../../modules/serializers/compact/plainSerializer")
local recordSerializer = require("../../modules/serializers/recordSerializer")

-- One step, typed where it is written: the old solver takes the shape of the first entry for a
-- whole list written inline.
local function step(migration: KuraTypes.Migration): KuraTypes.Migration
    return migration
end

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

    spec.test("a serializer round-trips, and the stored value is the encoded one", function(expect)
        local registry = empty()
        declareSlice(registry, {
            key = "position",
            default = { x = 0, y = 0 },
            serializer = {
                serialize = function(value: unknown): unknown
                    local point = value :: { x: number, y: number } -- the slice's own value: a serializer is given it erased
                    return `{point.x};{point.y}`
                end,
                deserialize = function(stored: unknown): unknown
                    local x, y = string.match(tostring(stored), "^(-?%d+);(-?%d+)$")
                    return { x = tonumber(x), y = tonumber(y) }
                end,
            },
        })
        local entry = registry.slices.position
        local encoded = encodeSlices(registry, { position = { x = 3, y = -4 } }, {})
        expect.equal(encoded, { position = "3;-4" })
        expect.equal(#entry.serializers, 1, "one serializer is version 1")
        expect.equal(entry.serializers[1].deserialize(encoded.position), { x = 3, y = -4 })
    end)

    spec.test(
        "a serializer list keeps its order and saves with its last entry; anything else is refused",
        function(expect)
            local function tagged(tag: string): SliceTypes.Serializer
                return {
                    serialize = function(value: unknown): unknown
                        return { tag = tag, value = value }
                    end,
                    deserialize = function(stored: unknown): unknown
                        local fields: { [unknown]: unknown } = asTable(stored) or {}
                        return fields.value
                    end,
                }
            end
            local registry = empty()
            local entry =
                declareSlice(registry, { key = "home", default = 1, serializer = { tagged("a"), tagged("b") } })
            expect.equal(#entry.serializers, 2)
            expect.equal(encodeSlices(registry, { home = 4 }, {}), { home = { tag = "b", value = 4 } })
            local noDecode: unknown = { serialize = tostring }
            local refused: { [string]: unknown } = {
                ["an empty list"] = {},
                ["a list with a hole"] = { [1] = tagged("a"), [3] = tagged("c") },
                ["an entry with no deserialize"] = { tagged("a") :: unknown, noDecode },
                ["a serializer with no deserialize"] = noDecode,
                ["a function"] = tostring,
            }
            for name, serializer in refused do
                local message = expect.fails(function()
                    declareSlice(empty(), { key = "home", default = 1, serializer = serializer })
                end, name)
                expect.truthy(string.find(message, "neither one serializer nor a list", 1, true) ~= nil, message)
            end
        end
    )

    spec.test("a step is an up or a move, and a label is unique in its slice and not reserved", function(expect)
        local function same(value: unknown): unknown
            return value
        end
        local function take(_: unknown, sources: { [string]: unknown }): unknown
            return sources.box
        end
        local function count(_: { [string]: unknown }): number
            return 0
        end
        local entry = declareSlice(empty(), {
            key = "bag",
            default = 0,
            migrations = {
                step({ up = same }),
                step({ label = "renamed", up = same }),
                step({ reads = { box = "retired" }, move = take, totals = { items = count }, loses = { items = true } }),
            },
        })
        expect.equal(#entry.migrations, 3)
        local refused: { [string]: { steps: { KuraTypes.Migration }, says: string } } = {
            ["neither up nor move"] = {
                steps = { { up = same }, { label = "later" } },
                says = 'slice "bag" step 2 ("later") needs an up function, or a move function',
            },
            ["both up and move"] = {
                steps = { { up = same, reads = { box = "retired" }, move = take } },
                says = "has both up and move",
            },
            ["reads without move"] = {
                steps = { { up = same, reads = { box = "retired" } } },
                says = "has reads but no move",
            },
            ["a move without reads"] = { steps = { { move = take } }, says = "a move with no slice in its reads" },
            ["reads that are not labels"] = {
                steps = { { move = take, reads = { box = "" } } },
                says = "reads that are not",
            },
            ["totals on a plain step"] = {
                steps = { step({ up = same, totals = { items = count } }) },
                says = "declares totals but is not a move",
            },
            ["loses on a plain step"] = {
                steps = { { up = same, loses = { items = true } } },
                says = "declares loses but is not a move",
            },
            ["loses a total it does not declare"] = {
                steps = {
                    step({
                        move = take,
                        reads = { box = "retired" },
                        totals = { items = count },
                        loses = { coins = true },
                    }),
                },
                says = 'loses "coins", which is not one of its totals',
            },
            ["a way back on a move"] = {
                steps = { { move = take, reads = { box = "retired" }, down = same } },
                says = "is a move and cannot declare a way back",
            },
            ["a label twice"] = {
                steps = { { label = "once", up = same }, { label = "once", up = same } },
                says = 'uses the label "once", which an earlier step uses',
            },
            ["the reserved label"] = { steps = { { label = "retired", up = same } }, says = 'the label "retired"' },
            ["an empty label"] = { steps = { { label = "", up = same } }, says = "a label that is not a string" },
        }
        for name, case in refused do
            local message = expect.fails(function()
                declareSlice(empty(), { key = "bag", default = 0, migrations = case.steps })
            end, name)
            expect.truthy(string.find(message, case.says, 1, true) ~= nil, message)
        end
    end)

    spec.test(
        "a live value holds no buffer; a serializer stores bytes as one unless the slice refuses",
        function(expect)
            expect.fails(function()
                declareSlice(empty(), { key = "blob", default = { data = buffer.create(4) } })
            end, "a default that holds a buffer, which every profile would share and could change")
            local function anything(_: unknown): boolean
                return true
            end
            local plain = declareSlice(empty(), { key = "plain", default = { data = "" }, validate = anything })
            local reason, detail = checkSlice(plain, { data = buffer.create(8) })
            expect.equal(reason, "Invalid", "a buffer in the live value of a slice with no serializer")
            expect.truthy(detail and string.find(detail, "live value", 1, true), detail)

            local default = { data = "" }
            local function declare(
                key: string,
                serializer: SerializerTypes.Serializer<typeof(default)>,
                refuse: boolean?
            )
                -- T is erased for the registry, as createStore does.
                local erased: SliceTypes.Definition = {
                    key = key,
                    default = default,
                    serializer = serializer :: any,
                    refuseBuffers = refuse,
                    validate = anything,
                }
                local registry = empty()
                return declareSlice(registry, erased), registry
            end
            local packed = declare("packed", compactSerializer(plainSerializer(default)))
            expect.equal((checkSlice(packed, { data = "x" })), nil)
            expect.equal((checkSlice(packed, { data = buffer.create(8) })), "Invalid", "even with a serializer")
            local bytes, registry = declare("bytes", recordSerializer(default, { data = bytesSerializer }))
            expect.equal((checkSlice(bytes, { data = "\0\255 any bytes" })), nil, "bytes in a string")
            local stored = asTable(encodeSlices(registry, { bytes = { data = "\0\255" } }, {}).bytes)
            expect.equal(if stored then type(stored.data) else nil, "buffer", "stored as a buffer")
            expect.fails(function()
                declare("strict", recordSerializer(default, { data = bytesSerializer }), true)
            end, "a slice that refuses buffers stored, with a serializer that stores one")
        end
    )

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
