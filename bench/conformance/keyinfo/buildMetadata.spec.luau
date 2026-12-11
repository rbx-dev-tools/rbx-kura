local KeyInfoFormat = require("./KeyInfoFormat")
local SpecTypes = require("../../spec/SpecTypes")
local buildMetadata = require("./buildMetadata")
local measureMetadata = require("./measureMetadata")

return function(spec: SpecTypes.Spec)
    spec.test("metadata holds the total it was asked for, in characters", function(expect)
        for _, total in KeyInfoFormat.TOTALS do
            local metadata = buildMetadata(KeyInfoFormat.PAIRS, total, KeyInfoFormat.ONE_BYTE_CHARACTER)
            local characters = measureMetadata(metadata)
            expect.equal(characters, total, `total {total}`)
        end
        for _, length in KeyInfoFormat.VALUE_LENGTHS do
            local metadata = buildMetadata(1, length + 1, KeyInfoFormat.ONE_BYTE_CHARACTER)
            expect.equal(metadata, { a = string.rep("x", length) }, `one value of {length}`)
        end
    end)

    spec.test("two byte characters count once as characters and twice as bytes", function(expect)
        local metadata = buildMetadata(KeyInfoFormat.PAIRS, 300, KeyInfoFormat.TWO_BYTE_CHARACTER)
        local characters, bytes = measureMetadata(metadata)
        expect.equal(characters, 300, "characters")
        expect.equal(bytes, 3 + 2 * 297, "bytes: three keys of one byte, 297 characters of values at two")
    end)

    spec.test("the values are as even as the total allows", function(expect)
        local metadata = buildMetadata(3, 301, "x")
        expect.equal(metadata, { a = string.rep("x", 100), b = string.rep("x", 99), c = string.rep("x", 99) }, "values")
    end)
end
