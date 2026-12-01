-- Checking what luau-lsp answered against what a case expects, per solver.
local CompletionTypes = require("./CompletionTypes")
local SpecTypes = require("../spec/SpecTypes")
local checkAnswer = require("./checkAnswer")

local function answer(items: { string }, hover: string?, errors: { string }): CompletionTypes.Answer
    local diagnostics: { CompletionTypes.Diagnostic } = {}
    for _, message in errors do
        table.insert(diagnostics, { line = 3, message = message, severity = 1 })
    end
    return { marker = "m", items = items, hover = hover, diagnostics = diagnostics }
end

return function(spec: SpecTypes.Spec)
    spec.test("the items expected must be offered, and nothing else when exact", function(expect)
        local case: CompletionTypes.Case = { marker = "m", what = "", expect = { items = { "a", "b" } } }
        expect.equal(checkAnswer(case, "old", answer({ "a", "b", "c" }, nil, {})), {})
        expect.equal(checkAnswer(case, "old", answer({ "a" }, nil, {})), { '"b" is not offered' })
        case.expect.exact = true
        expect.equal(#checkAnswer(case, "old", answer({ "a", "b", "c" }, nil, {})), 1)
        expect.equal(#checkAnswer(case, "new", nil), 1, "a mark the fixture lacks")
    end)

    spec.test("a solver's own expectation replaces the shared one", function(expect)
        local case: CompletionTypes.Case = {
            marker = "m",
            what = "",
            expect = { noError = true },
            new = { error = "Expected" },
        }
        local erring = answer({}, nil, { "TypeError: Expected this to be 'nil'" })
        expect.equal(#checkAnswer(case, "old", erring), 1)
        expect.equal(checkAnswer(case, "new", erring), {})
        expect.equal(#checkAnswer(case, "new", answer({}, nil, {})), 1)
    end)

    spec.test("the hover must show the piece of type expected", function(expect)
        local case: CompletionTypes.Case = { marker = "m", what = "", expect = { hover = "value: number" } }
        expect.equal(checkAnswer(case, "old", answer({}, "{ ok: true, value: number }", {})), {})
        expect.equal(#checkAnswer(case, "old", answer({}, "{ ok: true, value: 'a }", {})), 1)
        expect.equal(#checkAnswer(case, "old", answer({}, nil, {})), 1)
    end)
end
