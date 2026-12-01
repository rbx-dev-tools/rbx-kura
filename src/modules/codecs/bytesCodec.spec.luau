-- The bytes codec: any bytes in a string go to a buffer and back, and a slice holds them with no
-- buffer in its live value.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local bytesCodec = require("./bytesCodec")
local isStorable = require("../../libraries/isStorable")

return function(spec: SpecTypes.Spec)
    spec.test("any bytes go to a buffer and come back the same string", function(expect)
        for _, text in { "", "plain", "\0\1\2\255", string.rep("\xFF\xFE", 500) } do
            local stored = bytesCodec.encode(text)
            expect.equal(type(stored), "buffer")
            expect.truthy(isStorable(stored), "storable")
            expect.equal(bytesCodec.decode(stored), text)
        end
        expect.equal(isStorable("\255"), false, "the same bytes as a string are refused")
        expect.equal(bytesCodec.decode("stored before"), "stored before", "a string stored before")
    end)

    spec.test("what is not a string or a buffer is refused", function(expect)
        expect.fails(function()
            bytesCodec.decode(12)
        end, "a number stored")
        expect.fails(function()
            -- Wrong on purpose: the spec hands in what the codec type forbids to see it refused.
            bytesCodec.encode(buffer.create(1) :: any)
        end, "a buffer to encode")
    end)
end
