-- Keeps Roblox's naming convention true in the API tables: a call that yields ends with `Async`,
-- and only such a call does. A table of calls is one whose first header cell starts with "Call";
-- it must have a "Yields" column, whose cells start with "yes" or "no".
local SpecTypes = require("../../spec/SpecTypes")
local fs = require("@lune/fs")

local REFERENCE = "docs/reference/api.md"
local MODULES = "docs/modules"

local function cellsOf(line: string): { string }
    local cells: { string } = {}
    for cell in string.gmatch(string.sub(line, 2), "([^|]*)|") do
        table.insert(cells, (string.match(cell, "^%s*(.-)%s*$")) or "")
    end
    return cells
end

return function(spec: SpecTypes.Spec)
    spec.test("a call of the API tables ends with Async when it yields, and only then", function(expect)
        local pages: { string } = { REFERENCE }
        for _, name in fs.readDir(MODULES) do
            table.insert(pages, `{MODULES}/{name}`)
        end
        local checked = 0
        local wrong: { string } = {}
        for _, path in pages do
            local column: number? = nil
            local inTable = false
            for _, line in string.split((string.gsub(fs.readFile(path), "\r\n", "\n")), "\n") do
                if string.sub(line, 1, 1) ~= "|" then
                    inTable, column = false, nil
                    continue
                end
                local cells = cellsOf(line)
                if not inTable then
                    inTable = true
                    if string.match(cells[1] or "", "^Call") then
                        column = table.find(cells, "Yields")
                        if column == nil then
                            table.insert(wrong, `{path}: a table of calls with no "Yields" column`)
                        end
                    end
                    continue
                end
                local at = column
                if at == nil or string.match(cells[1] or "", "^%-+$") then
                    continue
                end
                local answer = string.match(cells[at] or "", "^%a+")
                -- A row that only points to another section says nothing.
                if answer == nil then
                    continue
                end
                if answer ~= "yes" and answer ~= "no" then
                    table.insert(wrong, `{path}: "{cells[at]}" is neither yes nor no`)
                    continue
                end
                -- Every `name(...)` of the first cell, without the handle before its dot.
                for call in string.gmatch(cells[1], "`([%a_][%w_%.]*)%(") do
                    local name = string.match(call, "[^%.]+$") or call
                    checked += 1
                    if (string.sub(name, -5) == "Async") ~= (answer == "yes") then
                        table.insert(wrong, `{path}: {name}, yields: {answer}`)
                    end
                end
            end
        end
        expect.equal(wrong, {})
        expect.truthy(checked > 60, `the tables are read ({checked} calls)`)
    end)
end
