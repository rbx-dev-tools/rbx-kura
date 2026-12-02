-- Where a Luau source names one of `names` as a global: each read, call or write of the name that
-- is not a field (`x.game`, `x:game`), a key of a table or of a table type (`{ game = 1 }`,
-- `{ game: string }`), nor a local. Comments and strings are left out (`blankLuauText`).
--
-- Not a scope analysis: once a file declares a local or a parameter of that name, every later use
-- of the name in the file is taken for it. A use before the first declaration is found.
local LibraryTypes = require("./LibraryTypes")
local blankLuauText = require("./blankLuauText")

-- Every position at which `pattern` matches in `text`, in order. A loop of `string.find`, not a
-- position capture of `string.gmatch`, which the Roblox definitions type as a string.
local function positionsOf(text: string, pattern: string): { number }
    local positions: { number } = {}
    local from = 1
    while true do
        local start, finish = string.find(text, pattern, from)
        if start == nil or finish == nil then
            return positions
        end
        table.insert(positions, start)
        from = math.max(finish, start) + 1
    end
end

-- The text of the statement in front of position `at`, from the start of its line.
local function lineBefore(code: string, at: number): string
    local start = at
    while start > 1 and string.sub(code, start - 1, start - 1) ~= "\n" do
        start -= 1
    end
    return string.sub(code, start, at - 1)
end

-- Whether position `at` is inside the parameter list of a function: an opening parenthesis
-- after the last `function` keyword in front of it that is not closed yet.
local function inParameters(code: string, at: number): boolean
    local before = string.sub(code, 1, at - 1)
    local last: number? = nil
    for _, position in positionsOf(before, "%f[%w_]function%f[^%w_]") do
        last = position
    end
    if last == nil then
        return false
    end
    local open = string.find(before, "(", last, true)
    if open == nil then
        return false
    end
    local depth = 0
    for index = open, #before do
        local char = string.sub(before, index, index)
        if char == "(" then
            depth += 1
        elseif char == ")" then
            depth -= 1
            if depth == 0 then
                return false
            end
        end
    end
    return depth > 0
end

local function isDeclaration(code: string, at: number): boolean
    local line = lineBefore(code, at)
    return string.match(line, "^%s*local%s+[%w_,%s:%.%?]*$") ~= nil
        or string.match(line, "^%s*local%s+function%s+$") ~= nil
        or string.match(line, "^%s*for%s+[%w_,%s]*$") ~= nil
        or inParameters(code, at)
end

local function findGlobalReads(source: string, names: { string }): { LibraryTypes.GlobalRead }
    local code = blankLuauText(source)
    local found: { LibraryTypes.GlobalRead } = {}
    for _, name in names do
        for _, at in positionsOf(code, `%f[%w_]{name}%f[^%w_]`) do
            if isDeclaration(code, at) then
                -- A local from here on: the file is read no further for this name.
                break
            end
            local before = string.match(string.sub(code, 1, at - 1), "(%S)%s*$")
            local after = string.sub(code, at + #name)
            local isCast = string.match(string.sub(code, 1, at - 1), "::%s*$") ~= nil
            local isField = before == "." or (before == ":" and not isCast)
            local isKey = (before == "{" or before == "," or before == ";")
                and (string.match(after, "^%s*=[^=]") ~= nil or string.match(after, "^%s*:[^:]") ~= nil)
            local method = string.match(after, "^:[%a_][%w_]*%s*[%(\"'{`]") ~= nil
            local typeKey = not method and string.match(after, "^%s*:[^:]") ~= nil
            if not isField and not isKey and not typeKey then
                local _, newlines = string.gsub(string.sub(code, 1, at), "\n", "")
                table.insert(found, { name = name, line = newlines + 1 })
            end
        end
    end
    table.sort(found, function(a: LibraryTypes.GlobalRead, b: LibraryTypes.GlobalRead): boolean
        return if a.line ~= b.line then a.line < b.line else a.name < b.name
    end)
    return found
end

return findGlobalReads
