-- The table of tunables in the requirements is the documentation of `ControlFormat` (design 18.1):
-- the same rows in the same order, and for each option its scopes, its default and whether Studio
-- and the tests force it.
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local fs = require("@lune/fs")

type Line = { row: string, scopes: { string }, default: string, development: string }

local REQUIREMENTS = "docs/requirements.md"
local MAX_KEY_BYTES = 4194304

local function readTable(): { Line }
    local lines: { Line } = {}
    local inside = false
    for _, text in string.split(fs.readFile(REQUIREMENTS), "\n") do
        if string.find(text, "| Tunable | Scope | Default | Studio and tests |", 1, true) == 1 then
            inside = true
        elseif inside and string.sub(text, 1, 1) ~= "|" then
            break
        elseif inside and string.sub(text, 1, 4) ~= "|---" then
            local cells = string.split(string.sub(text, 3, -3), " | ")
            table.insert(lines, {
                row = cells[1],
                scopes = string.split(cells[2], ", "),
                default = cells[3],
                development = cells[4],
            })
        end
    end
    return lines
end

-- What the default cell of the requirements says, compared with the default of the code.
local function sameDefault(
    text: string,
    value: boolean | number | ControlTypes.Mode | ControlTypes.Writes | ControlTypes.StorageOption | ControlTypes.Rollout | ControlTypes.UnknownKeys
): boolean
    if value == true then
        return text == "on" or string.sub(text, 1, 3) == "on;"
    elseif value == false then
        return text == "off" or string.find(text, "^off[:;]") ~= nil
    elseif type(value) == "number" then
        -- A size is described; a share is written as it is, in front of what it means.
        local written = tostring(value)
        return string.sub(text, 1, #written + 1) == written .. ":"
            or (value < MAX_KEY_BYTES and string.find(text, "under the 4 MiB", 1, true) ~= nil)
    end
    -- A name, alone or in front of what it means.
    local quoted = `\`{value}\``
    return text == quoted or string.sub(text, 1, #quoted + 1) == quoted .. ":"
end

return function(spec: SpecTypes.Spec)
    spec.test("every row of the requirements' table is in ControlFormat, in its order", function(expect)
        local lines = readTable()
        local rows: { string } = {}
        for _, row in ControlFormat.ROWS do
            table.insert(rows, row.row)
        end
        local documented: { string } = {}
        for _, line in lines do
            table.insert(documented, line.row)
        end
        expect.equal(rows, documented)
    end)

    spec.test("each option has the scopes, the default and the development rule of its row", function(expect)
        local byRow: { [string]: Line } = {}
        for _, line in readTable() do
            byRow[line.row] = line
        end
        local listed: { [string]: boolean } = {}
        for _, row in ControlFormat.ROWS do
            local line = byRow[row.row]
            if row.kind == "options" and line ~= nil then
                for _, name in row.options do
                    listed[name] = true
                    local option = ControlFormat.OPTIONS[name]
                    expect.truthy(option ~= nil, `{name} is an option`)
                    if option ~= nil then
                        local scopes: { string } = {}
                        for _, scope in option.scopes do
                            table.insert(scopes, scope)
                        end
                        local later = ControlFormat.SCOPES_LATER[name]
                        if later ~= nil then
                            table.insert(scopes, later.scope)
                        end
                        table.sort(scopes)
                        local documented = table.clone(line.scopes)
                        table.sort(documented)
                        expect.equal(scopes, documented, `the scopes of {name}`)
                        expect.truthy(sameDefault(line.default, option.default), `the default of {name}`)
                        local forced = string.sub(line.development, 1, 9) == "forced on"
                        expect.equal(option.development == "forced", forced, `whether {name} is forced`)
                    end
                end
            end
        end
        for name in ControlFormat.OPTIONS do
            expect.truthy(listed[name], `{name} has its row in the requirements`)
        end
    end)
end
