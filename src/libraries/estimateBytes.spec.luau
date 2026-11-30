-- The size estimated with no JSON encoder (estimateBytes), buffers included, checked against the
-- bench's stable text of a value, which writes a buffer in base64 too, and against the bench's
-- emulation of HttpService:JSONEncode, which the estimate must never fall short of.
local LibraryFormat = require("./LibraryFormat")
local SpecTypes = require("../../bench/spec/SpecTypes")
local bufferOf = require("../../bench/spec/bufferOf")
local createPrng = require("../../bench/sim/createPrng")
local encodeRobloxJson = require("../../bench/fakes/encodeRobloxJson")
local estimateBytes = require("./estimateBytes")
local isFiniteNumber = require("./isFiniteNumber")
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

    spec.test("a number counts at least what the encoder writes", function(expect)
        expect.equal(estimateBytes(1e17), #"100000000000000000", "an integer written with all its digits")
        expect.equal(estimateBytes(-1e17), #"-100000000000000000")
        expect.equal(estimateBytes(-0), #"-0.0")
        expect.equal(estimateBytes(0), 1)
        expect.equal(estimateBytes(12), 2)
        expect.equal(estimateBytes(2 ^ -16), #"0.0000152587890625", "fixed notation below 1e-4")
        for _, number in { 1e17, -0, 2 ^ -16, 2 ^ 63, -2 ^ 63, 1e20, 1e21, 0.1, 1 / 3, 1e-5, 1e-4, 5e-324 } do
            local gap = estimateBytes(number) - #encodeRobloxJson(number)
            expect.truthy(gap >= 0, `{number}: {gap}`)
        end
    end)

    spec.test("a random number is never estimated shorter than the encoder writes it", function(expect)
        local prng = createPrng(17)
        local bits = buffer.create(8)
        local checked = 0
        for round = 1, 20000 do
            local number: number
            local kind = round % 5
            if kind == 0 then
                -- Any double: random bits, the non-finite ones skipped.
                buffer.writeu32(bits, 0, prng.integer(0, 0xFFFFFFFF))
                buffer.writeu32(bits, 4, prng.integer(0, 0xFFFFFFFF))
                number = buffer.readf64(bits, 0)
            elseif kind == 1 then
                number = prng.integer(-0x7FFFFFFF, 0x7FFFFFFF) * 2 ^ prng.integer(-40, 60)
            elseif kind == 2 then
                number = prng.integer(-999999, 999999) / 10 ^ prng.integer(0, 12)
            elseif kind == 3 then
                number = prng.integer(1, 9) * 10 ^ prng.integer(-30, 30)
            else
                number = prng.range(-1, 1) * 10 ^ prng.integer(-8, 24)
            end
            if isFiniteNumber(number) then
                checked += 1
                local gap = estimateBytes(number) - #encodeRobloxJson(number)
                expect.truthy(gap >= 0, `{string.format("%.17g", number)}: {gap}`)
            end
        end
        expect.truthy(checked > 19000, `{checked} numbers checked`)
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
