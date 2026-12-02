-- Keeps the user documentation true to the code: every block of the pages is what its fixture
-- shows (the fixtures are analysed by `lune run analyze` and `lune run completion`, and run by
-- their specs), the reference pages list every reason and every option, and the site's navigation
-- or its Internals page lists every page.
local ControlFormat = require("../../../src/core/control/ControlFormat")
local DocsFormat = require("./DocsFormat")
local Kura = require("../../../src")
local SpecTypes = require("../../spec/SpecTypes")
local adviceFor = require("./reference/adviceFor")
local fs = require("@lune/fs")
local listFixtures = require("./listFixtures")
local readExample = require("./readExample")
local syncPage = require("./syncPage")

local REASONS = "docs/reference/reasons.md"
local OPTIONS = "docs/reference/options.md"
-- The internal pages are left out of the sidebar and listed on this page.
local INTERNALS = "docs/internals.md"

local function read(path: string): string
    return (string.gsub(fs.readFile(path), "\r\n", "\n"))
end

local function holds(text: string, piece: string): boolean
    return string.find(text, piece, 1, true) ~= nil
end

-- The literals of the union `Reason`, read from the source that declares it.
local function reasons(): { string }
    local source = read("src/ResultTypes.luau")
    local block = string.match(source, "export type Reason =\n(.-)\n\n") or ""
    local found: { string } = {}
    for _, line in string.split(block, "\n") do
        local code = string.match(line, "^(.-)%-%-") or line
        for reason in string.gmatch(code, '"(%a+)"') do
            table.insert(found, reason)
        end
    end
    return found
end

-- A default as the table of the options page writes it.
local function written(default: unknown): string
    if type(default) == "boolean" then
        return if default then "on" else "off"
    elseif type(default) == "number" and default % 1 ~= 0 then
        return tostring(default)
    elseif type(default) == "number" then
        local digits = string.format("%d", default)
        return (string.gsub(digits, "^(%d+)(%d%d%d)$", "%1,%2"))
    end
    return `\`"{tostring(default)}"\``
end

local function pagesBelow(folder: string, into: { string })
    for _, name in fs.readDir(folder) do
        local path = `{folder}/{name}`
        if fs.isDir(path) then
            pagesBelow(path, into)
        elseif string.sub(name, -3) == ".md" then
            table.insert(into, path)
        end
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("every block of the pages is what its example shows: `lune run docs` writes them", function(expect)
        for _, path in DocsFormat.PAGES do
            local page = read(path)
            local synced = syncPage(page, readExample)
            expect.equal(synced.problems, {}, path)
            expect.truthy(synced.text == page, `{path} differs from its examples: run "lune run docs"`)
        end
    end)

    spec.test("every example is shown on a page", function(expect)
        local shown: { [string]: boolean } = {}
        for _, path in DocsFormat.PAGES do
            -- A piece shows its fixture, which its spec still runs whole.
            for _, name in syncPage(read(path), readExample).shown do
                shown[string.match(name, "^([^.]+)") or name] = true
            end
        end
        local fixtures = listFixtures()
        expect.truthy(#fixtures > 0, "the fixtures are found")
        for _, name in fixtures do
            expect.truthy(shown[name], `no page shows the example {name}`)
        end
    end)

    spec.test("the reasons page explains every reason, with the advice of its example", function(expect)
        local page = read(REASONS)
        local all = reasons()
        expect.truthy(#all > 30, "the union is read")
        for _, reason in all do
            local cell = string.match(page, `\n| \`{reason}\` | [^|]* | (%a+)`)
            expect.truthy(cell, `{REASONS} has no row for {reason}`)
            -- Luau cannot tell that a text read from the union's own source is one of its members.
            local advice = adviceFor((reason :: unknown) :: Kura.Reason)
            expect.equal(cell and string.lower(cell), advice, `the advice for {reason}`)
        end
    end)

    spec.test("the options page lists every option with its scopes, default and Studio rule", function(expect)
        local page = read(OPTIONS)
        for name, option in ControlFormat.OPTIONS do
            local scopes = table.concat(option.scopes, ", ")
            local studio = if option.development == "forced" then "forced" else "as set"
            local anchor = string.lower(name)
            local row = `| [\`{name}\`](#{anchor}) | {scopes} | {written(option.default)} | {studio} |`
            expect.truthy(holds(page, row), `{OPTIONS} lacks the row: {row}`)
            expect.truthy(holds(page, `### \`{name}\``), `{OPTIONS} has no section for {name}`)
        end
        for scope, fields in ControlFormat.FIELDS do
            for field in fields do
                expect.truthy(holds(page, `\`{field}\``), `{OPTIONS} does not name the {scope} field {field}`)
            end
        end
    end)

    spec.test("the navigation of the site, or its Internals page, lists every page", function(expect)
        local navigation = string.match(read("mkdocs.yml"), "\nnav:\n(.*)$") or ""
        local internals = read(INTERNALS)
        local pages: { string } = {}
        pagesBelow("docs", pages)
        for _, path in pages do
            local relative = string.sub(path, #"docs/" + 1)
            local listed = holds(navigation, `: {relative}\n`) or holds(internals, `]({relative})`)
            expect.truthy(listed, `neither mkdocs.yml nor {INTERNALS} lists {relative}`)
        end
    end)
end
