-- The marks of a completion fixture: where they are, and the version of the text each one makes.
local SpecTypes = require("../spec/SpecTypes")
local findMarkers = require("./findMarkers")
local placeMarker = require("./placeMarker")

local SOURCE = table.concat({
    "local a = data.--[[@first]]balance + data.--[[@second]]balance",
    "f({",
    "    key = 1,",
    "    --[[@field]]maxBytes = 4000,",
    "})",
    'g(data, --[[@typo="ten")]]10)',
}, "\n")

return function(spec: SpecTypes.Spec)
    spec.test("each mark is found at its place in the clean text, with the name its hover asks", function(expect)
        local markers = findMarkers(SOURCE)
        expect.equal(#markers, 4)
        expect.equal(markers[1], {
            name = "first",
            kind = "complete",
            position = { line = 0, character = 15 },
            hover = { line = 0, character = 13 },
        })
        expect.equal(markers[2].position, { line = 0, character = 30 }, "counted after the first mark is out")
        expect.equal(markers[3].hover, nil, "nothing before the mark to hover")
        expect.equal(markers[4].kind, "variant")
        expect.fails(function()
            findMarkers("--[[@x]]a --[[@x]]b")
        end, "a name used twice")
    end)

    spec.test("the clean text keeps every word and drops every mark", function(expect)
        expect.equal(
            placeMarker(SOURCE, nil).text,
            table.concat({
                "local a = data.balance + data.balance",
                "f({",
                "    key = 1,",
                "    maxBytes = 4000,",
                "})",
                "g(data, 10)",
            }, "\n")
        )
    end)

    spec.test("a completion mark takes out its word, and a whole field when the word starts one", function(expect)
        local second = placeMarker(SOURCE, "second")
        expect.equal(string.split(second.text, "\n")[1], "local a = data.balance + data.")
        expect.equal(second.position, { line = 0, character = 30 })
        local field = placeMarker(SOURCE, "field")
        expect.equal(string.split(field.text, "\n")[4], "    ")
        expect.equal(field.position, { line = 3, character = 4 })
    end)

    spec.test("a completion mark can be placed with a variant of another line", function(expect)
        local placed = placeMarker(SOURCE, "field", "typo")
        local lines = string.split(placed.text, "\n")
        expect.equal(lines[4], "    ")
        expect.equal(lines[6], 'g(data, "ten")')
        expect.equal(placed.position, { line = 3, character = 4 })
        expect.fails(function()
            placeMarker(SOURCE, "field", "missing")
        end)
    end)

    spec.test("a variant replaces the rest of its line", function(expect)
        expect.equal(string.split(placeMarker(SOURCE, "typo").text, "\n")[6], 'g(data, "ten")')
        expect.fails(function()
            placeMarker(SOURCE, "missing")
        end)
    end)
end
