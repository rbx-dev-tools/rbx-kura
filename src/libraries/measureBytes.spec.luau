-- The size of a value is the length of the services' JSON encoder (measureBytes): in the bench,
-- the fakes' HttpService:JSONEncode, so the library refuses a value exactly where the fake data
-- store does.
local SpecTypes = require("../../bench/spec/SpecTypes")
local encodeRobloxJson = require("../../bench/fakes/encodeRobloxJson")
local estimateBytes = require("./estimateBytes")
local measureBytes = require("./measureBytes")

return function(spec: SpecTypes.Spec)
    spec.test("with an encoder, the size is the length of what it writes", function(expect)
        local values: { unknown } = {
            { coins = 12, name = "plain text", tags = { "a", "b" }, ratio = 0.1 },
            buffer.create(100_000),
            { blob = buffer.fromstring(string.rep("HelloFromRoblox", 40)), level = 3 },
        }
        for index, value in values do
            expect.equal(measureBytes(value, encodeRobloxJson), #encodeRobloxJson(value), `value {index}`)
        end
        expect.equal(measureBytes(buffer.create(100_000), encodeRobloxJson) < 100, true, "zeros compress")
        expect.equal(
            measureBytes(true, function(_: unknown): string
                return "exactly"
            end),
            7,
            "whatever the encoder writes"
        )
    end)

    spec.test("without an encoder, the size is estimated", function(expect)
        local value = { blob = buffer.create(300), coins = 12 }
        expect.equal(measureBytes(value), estimateBytes(value))
        expect.equal(measureBytes(buffer.create(300)), 35 + 400 + 1, "a buffer as base64, and the longer key")
    end)
end
