local SpecTypes = require("../../spec/SpecTypes")
local syncPage = require("./syncPage")

local SHOWN: { [string]: string } = { ["group/one"] = "local a = 1\n\nreturn a" }

local function shownOf(name: string): string?
    return SHOWN[name]
end

local function page(...: string): string
    return table.concat({ ... }, "\n")
end

return function(spec: SpecTypes.Spec)
    spec.test("a marked block takes what its fixture shows, at its own indent", function(expect)
        local synced =
            syncPage(page("# Title", "  <!-- example: group/one -->", "  ```luau", "  old", "  ```", "after"), shownOf)
        expect.equal(
            synced.text,
            page(
                "# Title",
                "  <!-- example: group/one -->",
                "  ```luau",
                "  local a = 1",
                "",
                "  return a",
                "  ```",
                "after"
            )
        )
        expect.equal(synced.shown, { "group/one" })
        expect.equal(synced.problems, {})
    end)

    spec.test("a block with no example, a marker with no block and an unknown name are problems", function(expect)
        local synced = syncPage(
            page(
                "```luau",
                "x",
                "```",
                "<!-- example: group/one -->",
                "text",
                "<!-- example: group/two -->",
                "```luau",
                "kept",
                "```"
            ),
            shownOf
        )
        expect.equal(#synced.problems, 3, table.concat(synced.problems, "; "))
        expect.truthy(string.find(synced.text, "kept", 1, true), "an unknown example keeps its block")
    end)

    spec.test("other blocks are left alone", function(expect)
        local text = page("```text", "x", "```", "```json", "{}", "```", "")
        local synced = syncPage(text, shownOf)
        expect.equal(synced.text, text)
        expect.equal(synced.problems, {})
    end)
end
