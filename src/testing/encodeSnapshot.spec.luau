-- encodeSnapshot and decodeSnapshot (design 30.8): a buffer at any depth goes to its JSON form and
-- comes back byte for byte; anything else is copied as it is.
local SpecTypes = require("../../bench/spec/SpecTypes")
local decodeSnapshot = require("./decodeSnapshot")
local encodeSnapshot = require("./encodeSnapshot")

-- A list of values of mixed types: a literal of them would be typed by its first item.
local function list(...: unknown): { unknown }
    return { ... }
end

return function(spec: SpecTypes.Spec)
    spec.test("a buffer at any depth is written in base64 and read back", function(expect)
        local bytes = buffer.fromstring("ab")
        local value = { name = "box", parts = list(bytes, 3) }
        local encoded = encodeSnapshot(value)
        expect.equal(encoded, { name = "box", parts = list({ ["$buffer"] = "YWI=" }, 3) })
        local decoded = decodeSnapshot(encoded)
        expect.equal(decoded, value)
    end)

    spec.test("a $buffer field that is not alone or not base64 stays a table", function(expect)
        for _, kept in list({ ["$buffer"] = "YWI=", other = 1 }, { ["$buffer"] = "not base64" }) do
            expect.equal(decodeSnapshot(kept), kept)
        end
    end)
end
