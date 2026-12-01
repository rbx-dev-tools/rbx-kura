local SpecTypes = require("../spec/SpecTypes")
local hasText = require("./hasText")

return function(spec: SpecTypes.Spec)
    spec.test("finds a part as plain text, its pattern characters read as themselves", function(expect)
        expect.truthy(hasText("a (b) | 1.5%", "(b) | 1.5%"), "pattern characters")
        expect.truthy(not hasText("a1b", "a.b"), "a dot is a dot")
        expect.truthy(hasText("anything", ""), "the empty part")
        expect.truthy(not hasText("short", "shorter"), "a longer part")
    end)
end
