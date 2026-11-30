-- Asks luau-lsp what a developer sees in one fixture (requirement A16). The clean text is opened
-- first: its diagnostics, and the hover at each mark that follows a name. Then each mark gets its
-- own version of the file, with the variant its case names if any: a completion mark asks for
-- completion there, a variant for the diagnostics of its version.
local CompletionTypes = require("./CompletionTypes")
local findMarkers = require("./findMarkers")
local fs = require("@lune/fs")
local placeMarker = require("./placeMarker")
local readDiagnostics = require("./readDiagnostics")
local readHover = require("./readHover")
local readItems = require("./readItems")

local function probeFixture(
    client: CompletionTypes.Client,
    solver: CompletionTypes.Solver,
    rootUri: string,
    fixture: CompletionTypes.Fixture
): CompletionTypes.FixtureAnswer
    local path = fixture.path
    local source = fs.readFile(path)
    local withOf: { [string]: string } = {}
    for _, case in fixture.cases do
        if case.with ~= nil then
            withOf[case.marker] = case.with
        end
    end
    local uri = `{rootUri}/{path}`
    local document = { uri = uri }
    local version = 1
    client.notify("textDocument/didOpen", {
        textDocument = { uri = uri, languageId = "luau", version = version, text = placeMarker(source, nil).text },
    })
    local clean = readDiagnostics(client.request("textDocument/diagnostic", { textDocument = document }))
    local answers: { [string]: CompletionTypes.Answer } = {}
    local markers = findMarkers(source)
    for _, marker in markers do
        local hover = marker.hover
        answers[marker.name] = {
            marker = marker.name,
            items = {},
            hover = if hover
                then readHover(client.request("textDocument/hover", { textDocument = document, position = hover }))
                else nil,
            diagnostics = {},
        }
    end
    for _, marker in markers do
        local placed = placeMarker(source, marker.name, withOf[marker.name])
        version += 1
        client.notify("textDocument/didChange", {
            textDocument = { uri = uri, version = version },
            contentChanges = { { text = placed.text } },
        })
        local answer = answers[marker.name]
        if marker.kind == "complete" then
            answer.items = readItems(
                client.request("textDocument/completion", { textDocument = document, position = placed.position })
            )
        else
            answer.diagnostics = readDiagnostics(client.request("textDocument/diagnostic", { textDocument = document }))
        end
    end
    client.notify("textDocument/didClose", { textDocument = document })
    return { fixture = path, solver = solver, clean = clean, answers = answers }
end

return probeFixture
