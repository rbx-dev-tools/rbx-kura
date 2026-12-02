-- The size of a record from its parts is the length of its JSON, to the byte (requirement E7).
local SliceTypes = require("../slices/SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local encodeRobloxJson = require("../../../bench/fakes/encodeRobloxJson")
local recordBytes = require("./recordBytes")

return function(spec: SpecTypes.Spec)
    local meta = {
        owner = { sessionId = "job-a#1", epoch = 3, renewCount = 41 },
        lastSession = { session = "job-a#1", revision = 41 },
        versions = { coins = 2, pets = 1 },
        serializers = { coins = 1 },
        inbox = { { from = "u1234567890", amount = 5 } },
    }
    local records: { [string]: { [string]: unknown } } = {
        empty = { format = 2, data = {}, meta = meta },
        one = { format = 2, data = { coins = { balance = 12 } }, meta = meta },
        several = {
            format = 2,
            data = {
                coins = { balance = 1e17 },
                ['na"me\n'] = 'a text with a "quote", a  and an e acute \u{E9}',
                items = { { id = "sword", level = 3 }, { id = "shield", level = -0.5 } },
                flags = { true, false },
                blob = buffer.fromstring(string.rep("ab", 200)),
            },
            meta = meta,
        },
        noMeta = { format = 2, data = { a = 1 } },
    }

    spec.test("the sum of the parts is the length of the whole, whatever the record holds", function(expect)
        for name, record in records do
            expect.equal(recordBytes(record, {}, encodeRobloxJson), #encodeRobloxJson(record), name)
        end
    end)

    spec.test("a form measured once is not encoded again, and a changed one is", function(expect)
        local encoded = 0
        local function counting(value: unknown): string
            if type(value) == "table" and (value :: { [string]: unknown }).balance ~= nil then
                encoded += 1
            end
            return encodeRobloxJson(value)
        end
        local stored = { balance = 12 }
        local forms: { [string]: SliceTypes.StoredForm } =
            { coins = { live = stored, stored = stored, pair = { serializer = 0, version = 0 } } }
        local record: { [string]: unknown } = { format = 2, data = { coins = stored }, meta = meta }
        local first = recordBytes(record, forms, counting)
        expect.equal(first, #encodeRobloxJson(record))
        expect.equal(encoded, 1)
        expect.equal(recordBytes(record, forms, counting), first)
        expect.equal(encoded, 1, "the slice that did not change is not encoded for its size")

        local changed = { balance = 123456 }
        local after: { [string]: unknown } = { format = 2, data = { coins = changed }, meta = meta }
        expect.equal(recordBytes(after, forms, counting), #encodeRobloxJson(after), "a value the forms do not know")
        expect.equal(encoded, 2)
    end)

    spec.test("with no encoder the size is the estimate, never under the real one", function(expect)
        for name, record in records do
            expect.truthy(recordBytes(record, {}, nil) >= #encodeRobloxJson(record), name)
        end
    end)
end
