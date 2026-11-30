local SpecTypes = require("../spec/SpecTypes")
local redact = require("./redact")

return function(spec: SpecTypes.Spec)
    spec.test("every occurrence of every secret is replaced", function(expect)
        local text = "universes/1234567890/places/9876543210 refused key abc+/=%d, universe 1234567890"
        local cleaned = redact(text, { "abc+/=%d", "1234567890", "9876543210" })
        expect.equal(cleaned, "universes/[redacted]/places/[redacted] refused key [redacted], universe [redacted]")
    end)

    spec.test("an empty secret changes nothing", function(expect)
        expect.equal(redact("nothing to hide", { "" }), "nothing to hide")
        expect.equal(redact("nothing to hide", {}), "nothing to hide")
    end)
end
