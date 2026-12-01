-- encodeBase64 and decodeBase64: the vectors of RFC 4648, every byte value, and what decode refuses.
local SpecTypes = require("../../bench/spec/SpecTypes")
local decodeBase64 = require("./decodeBase64")
local encodeBase64 = require("./encodeBase64")

return function(spec: SpecTypes.Spec)
    spec.test("the vectors of RFC 4648 encode and decode", function(expect)
        local vectors = {
            { "", "" },
            { "f", "Zg==" },
            { "fo", "Zm8=" },
            { "foo", "Zm9v" },
            { "foob", "Zm9vYg==" },
            { "fooba", "Zm9vYmE=" },
            { "foobar", "Zm9vYmFy" },
        }
        for _, vector in vectors do
            expect.equal(encodeBase64(buffer.fromstring(vector[1])), vector[2])
            local decoded = decodeBase64(vector[2])
            expect.equal(if decoded ~= nil then buffer.tostring(decoded) else nil, vector[1])
        end
    end)

    spec.test("every byte value comes back", function(expect)
        local bytes = buffer.create(256)
        for value = 0, 255 do
            buffer.writeu8(bytes, value, value)
        end
        local decoded = decodeBase64(encodeBase64(bytes))
        expect.equal(if decoded ~= nil then buffer.tostring(decoded) else nil, buffer.tostring(bytes))
    end)

    spec.test("decode refuses what is not base64", function(expect)
        for _, text in { "Zg=", "Z===", "Zg=a", "Zm9v!A==", "=Zm9", "Zg==Zg==" } do
            expect.equal(decodeBase64(text), nil, text)
        end
    end)
end
