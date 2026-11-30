-- The size estimated with no JSON encoder (estimateBytes), buffers included, checked against the
-- bench's stable text of a value, which writes a buffer in base64 too, and against the bench's
-- emulation of HttpService:JSONEncode, which the estimate must never fall short of.
local LibraryFormat = require("./LibraryFormat")
local SpecTypes = require("../../bench/spec/SpecTypes")
local bufferOf = require("../../bench/spec/bufferOf")
local encodeRobloxJson = require("../../bench/fakes/encodeRobloxJson")
local estimateBytes = require("./estimateBytes")
local makeContent = require("../../bench/conformance/buffers/makeContent")
local stableEncode = require("../../bench/fakes/stableEncode")

return function(spec: SpecTypes.Spec)
    spec.test("a buffer counts as its base64 object", function(expect)
        -- {"m":null,"t":"buffer","base64":"..."}: 35 bytes around 4 per started group of 3.
        expect.equal(estimateBytes(buffer.create(0)), 35)
        expect.equal(estimateBytes(bufferOf(1)), 39)
        expect.equal(estimateBytes(bufferOf(1, 2, 3)), 39)
        expect.equal(estimateBytes(bufferOf(1, 2, 3, 4)), 43)
        expect.equal(estimateBytes(buffer.create(11)), 35 + 16, "too short for JSONEncode to compress")
        expect.equal(estimateBytes(buffer.create(12)), 35 + 16 + 1, "the zbase64 key it may get instead")
        expect.equal(estimateBytes(buffer.create(3000)), 35 + 4000 + 1)
        expect.truthy(table.isfrozen(LibraryFormat), "the constants cannot be changed")
    end)

    spec.test("the size estimated is the length of the stable text", function(expect)
        local mixed: { unknown } = { bufferOf(9), bufferOf(8, 7), { deep = bufferOf(1, 2, 3) } }
        local values: { unknown } = {
            buffer.create(0),
            bufferOf(1, 2),
            bufferOf(0, 255, 61, 62, 63),
            { blob = bufferOf(1, 2, 3, 4, 5), coins = 12, tags = { "a", "b" }, on = true },
            mixed,
            { level = 3.25, name = "plain text", ratio = -0.5 },
        }
        for index, value in values do
            expect.equal(estimateBytes(value), #stableEncode(value), `value {index}`)
        end
        expect.equal(
            stableEncode(bufferOf(0, 16, 131, 16, 81, 135, 32, 146, 139, 48, 211, 143)),
            '{"m":null,"t":"buffer","base64":"ABCDEFGHIJKLMNOP"}',
            "the bytes are standard base64"
        )
        expect.equal(stableEncode(bufferOf(255)), '{"m":null,"t":"buffer","base64":"/w=="}', "padding")
        expect.equal(stableEncode(bufferOf(251, 255)), '{"m":null,"t":"buffer","base64":"+/8="}', "padding")
    end)

    spec.test("a string counts its escapes as the encoder writes them", function(expect)
        local values: { unknown } = {
            "a \\ backslash",
            "\\\\",
            'a " quote',
            "a \n newline, a \t tab, a \r return, a \b backspace, a \f form feed",
            "a \1 control, a \0 nul, a \31 unit separator",
            "a \127 delete, an \u{E9} accent, a / slash",
            { ['key \\ with " escapes\n'] = "\\" },
        }
        for index, value in values do
            expect.equal(estimateBytes(value), #encodeRobloxJson(value), `value {index}`)
        end
        expect.equal(estimateBytes("\\"), 4, "a backslash is written as two")
    end)

    spec.test("a buffer is never estimated shorter than JSONEncode writes it", function(expect)
        local most = 0
        for _, kind in { "zeros", "repetitive", "packed", "random" } do
            local whole = makeContent(kind, 400)
            for size = 0, 400 do
                local bytes = buffer.create(size)
                buffer.copy(bytes, 0, whole, 0, size)
                local gap = estimateBytes(bytes) - #encodeRobloxJson(bytes)
                expect.truthy(gap >= 0, `{kind} of {size} bytes: {gap}`)
                most = math.max(most, gap)
            end
        end
        expect.truthy(most > 100, "a buffer that compresses well is overestimated")
    end)
end
