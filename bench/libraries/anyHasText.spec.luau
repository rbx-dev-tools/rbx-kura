local SpecTypes = require("../spec/SpecTypes")
local anyHasText = require("./anyHasText")

return function(spec: SpecTypes.Spec)
    spec.test("finds a plain part in any of the texts, pattern characters included", function(expect)
        local lines = { "| a | 1.5 |", "the load of u1 is refused (Corrupt): slice %s" }
        expect.equal(anyHasText(lines, "(Corrupt)"), true)
        expect.equal(anyHasText(lines, "%s"), true)
        expect.equal(anyHasText(lines, "1.5 |"), true)
        expect.equal(anyHasText(lines, "1x5"), false, "a dot is a dot")
        expect.equal(anyHasText({}, "anything"), false)
    end)
end
