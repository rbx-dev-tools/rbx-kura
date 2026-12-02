local SpecTypes = require("../../spec/SpecTypes")
local shownSource = require("./shownSource")

-- The fixtures of these tests are built line by line, so this file holds no marker line of its own.
local function fixture(...: string): string
    return table.concat({ ... }, "\n")
end

return function(spec: SpecTypes.Spec)
    spec.test("the lines between the two markers are shown, without their shared indent", function(expect)
        local text = fixture(
            "local hidden = 1",
            "return function()",
            "    --- page",
            "",
            "    local a = 1",
            "    if a then",
            "        print(a)",
            "    end",
            "",
            "    --- end",
            "end"
        )
        expect.equal(shownSource(text), "local a = 1\nif a then\n    print(a)\nend")
    end)

    spec.test("without a closing line everything after the opening one is shown", function(expect)
        expect.equal(shownSource(fixture("local hidden = 1", "--- page", "return 1", "")), "return 1")
    end)

    spec.test("a line that says how it is shown is replaced, and keeps its indent", function(expect)
        local text = fixture(
            "--- page",
            "do",
            '    local A = require("../src") -- shown: local A = require(ServerStorage.A)',
            "end"
        )
        expect.equal(shownSource(text), "do\n    local A = require(ServerStorage.A)\nend")
    end)

    spec.test("a piece shows its own lines alone, and its markers never show", function(expect)
        local text = fixture(
            "return function()",
            "    --- page",
            "    local a = 1",
            "    --- piece more",
            "    if a then",
            "        print(a)",
            "    end",
            "    --- end piece",
            "    return a",
            "    --- end",
            "end"
        )
        expect.equal(shownSource(text, "more"), "if a then\n    print(a)\nend")
        expect.equal(shownSource(text), "local a = 1\nif a then\n    print(a)\nend\nreturn a")
        expect.equal(shownSource(text, "other"), nil, "a piece that is not there")
    end)

    spec.test("a fixture with no opening line shows nothing", function(expect)
        expect.equal(shownSource("return 1\n"), nil)
    end)
end
