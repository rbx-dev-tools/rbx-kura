-- The size estimated with no JSON encoder (estimateBytes), buffers included, checked against the
-- bench's stable text of a value, which writes a buffer in base64 too.
local SpecTypes = require("../../bench/spec/SpecTypes")
local estimateBytes = require("./estimateBytes")
local stableEncode = require("../../bench/fakes/stableEncode")

local function bytes(...: number): buffer
    local values = { ... }
    local made = buffer.create(#values)
    for index, value in values do
        buffer.writeu8(made, index - 1, value)
    end
    return made
end

return function(spec: SpecTypes.Spec)
    spec.test("a buffer counts as its base64 object", function(expect)
        -- {"m":null,"t":"buffer","base64":"..."}: 35 bytes around 4 per started group of 3.
        expect.equal(estimateBytes(buffer.create(0)), 35)
        expect.equal(estimateBytes(bytes(1)), 39)
        expect.equal(estimateBytes(bytes(1, 2, 3)), 39)
        expect.equal(estimateBytes(bytes(1, 2, 3, 4)), 43)
        expect.equal(estimateBytes(buffer.create(3000)), 35 + 4000)
    end)

    spec.test("the size estimated is the length of the stable text", function(expect)
        local mixed: { unknown } = { bytes(9), bytes(8, 7), { deep = bytes(1, 2, 3) } }
        local values: { unknown } = {
            buffer.create(0),
            bytes(1, 2),
            bytes(0, 255, 61, 62, 63),
            { blob = bytes(1, 2, 3, 4, 5), coins = 12, tags = { "a", "b" }, on = true },
            mixed,
            { level = 3.25, name = "plain text", ratio = -0.5 },
        }
        for index, value in values do
            expect.equal(estimateBytes(value), #stableEncode(value), `value {index}`)
        end
        expect.equal(
            stableEncode(bytes(0, 16, 131, 16, 81, 135, 32, 146, 139, 48, 211, 143)),
            '{"m":null,"t":"buffer","base64":"ABCDEFGHIJKLMNOP"}',
            "the bytes are standard base64"
        )
        expect.equal(stableEncode(bytes(255)), '{"m":null,"t":"buffer","base64":"/w=="}', "padding")
        expect.equal(stableEncode(bytes(251, 255)), '{"m":null,"t":"buffer","base64":"+/8="}', "padding")
    end)
end
