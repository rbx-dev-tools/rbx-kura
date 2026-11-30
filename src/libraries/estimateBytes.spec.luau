-- The size a data store counts (measureBytes), buffers included, checked against the fake.
local SpecTypes = require("../../bench/spec/SpecTypes")
local measureBytes = require("./measureBytes")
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
    spec.test("a buffer counts as the base64 object a data store writes", function(expect)
        -- {"m":null,"t":"buffer","base64":"..."}: 35 bytes around 4 per started group of 3.
        expect.equal(measureBytes(buffer.create(0)), 35)
        expect.equal(measureBytes(bytes(1)), 39)
        expect.equal(measureBytes(bytes(1, 2, 3)), 39)
        expect.equal(measureBytes(bytes(1, 2, 3, 4)), 43)
        expect.equal(measureBytes(buffer.create(3000)), 35 + 4000)
    end)

    spec.test("the size counted is the size the bench's fake stores", function(expect)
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
            expect.equal(measureBytes(value), #stableEncode(value), `value {index}`)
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
