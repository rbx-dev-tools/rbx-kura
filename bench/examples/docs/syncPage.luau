-- Writes into a page what its examples show. A `luau` block follows a line
-- `<!-- example: <group>/<name> -->`, invisible on the site and on GitHub, and holds what that
-- fixture shows, or one piece of it (`<group>/<name>.<piece>`). Every `luau` block of the page
-- needs such a line: what has none is a problem, as is a line with no block after it and a name
-- `shownOf` does not know. Pure.
local DocsTypes = require("./DocsTypes")

local MARKER = "^%s*<!%-%- example: ([%w_/%.]+) %-%->%s*$"

local function syncPage(page: string, shownOf: (name: string) -> string?): DocsTypes.Synced
    local lines = string.split((string.gsub(page, "\r\n", "\n")), "\n")
    local out: { string } = {}
    local shown: { string } = {}
    local problems: { string } = {}
    local index = 1
    while index <= #lines do
        local line = lines[index]
        local name = string.match(line, MARKER)
        local indent = string.match(line, "^(%s*)```luau%s*$")
        table.insert(out, line)
        index += 1
        if indent ~= nil then
            table.insert(problems, `line {index - 1}: a luau block with no example line before it`)
        end
        if name == nil then
            continue
        end
        local fence = string.match(lines[index] or "", "^(%s*)```luau%s*$")
        if fence == nil then
            table.insert(problems, `line {index - 1}: the example {name} has no luau block after it`)
            continue
        end
        table.insert(out, lines[index])
        index += 1
        local held: { string } = {}
        while index <= #lines and lines[index] ~= fence .. "```" do
            table.insert(held, lines[index])
            index += 1
        end
        local source = shownOf(name)
        if source == nil then
            table.insert(problems, `the example {name} does not exist or shows nothing`)
            table.move(held, 1, #held, #out + 1, out)
        else
            table.insert(shown, name)
            for _, code in string.split(source, "\n") do
                table.insert(out, if code == "" then "" else fence .. code)
            end
        end
        if index <= #lines then
            table.insert(out, lines[index])
            index += 1
        else
            table.insert(problems, `the block of the example {name} is not closed`)
        end
    end
    return { text = table.concat(out, "\n"), shown = shown, problems = problems }
end

return syncPage
