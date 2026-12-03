local SpecTypes = require("../../bench/spec/SpecTypes")
local asStrings = require("./asStrings")

type Color = "red" | "blue"

return function(spec: SpecTypes.Spec)
    spec.test("a list of literals is copied as strings, in order", function(expect)
        local colors: { Color } = { "red", "blue" }
        local copy = asStrings(colors)
        expect.equal(copy, { "red", "blue" })
        table.insert(copy, "green")
        expect.equal(#colors, 2, "a copy, not the list")
    end)
end
