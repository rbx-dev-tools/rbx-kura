-- The public API of the repository as lines, one per name a game can reach (`lune run api`):
-- for each entry (`listEntries`), every type it exports, followed through its aliases to the
-- body that defines it, a table type one line per member, and every value its returned table
-- names. A line is `<name> :: <what it is>`: a removal or a rename takes a name away, which only
-- a major version may do (`findRemoved`). Sorted, so the file changes only where the API does.
local ApiFormat = require("./ApiFormat")
local ApiTypes = require("./ApiTypes")
local fs = require("@lune/fs")
local listEntries = require("./listEntries")
local normalizeType = require("./normalizeType")
local parseTypes = require("./parseTypes")
local resolveRequire = require("../libraries/resolveRequire")
local returnedKeys = require("./returnedKeys")
local splitFields = require("./splitFields")

type Parsed = { requires: { [string]: string }, types: { [string]: ApiTypes.Declaration } }

local cache: { [string]: Parsed } = {}

local function parse(path: string): Parsed
    local known = cache[path]
    if known ~= nil then
        return known
    end
    local source = fs.readFile(path)
    local requires: { [string]: string } = {}
    for name, required in string.gmatch(source, '\nlocal ([%w_]+) = require%("([^"]+)"%)') do
        local file = if required ~= nil then resolveRequire(path, required) else nil
        if file ~= nil and name ~= nil then
            requires[name] = file
        end
    end
    local types: { [string]: ApiTypes.Declaration } = {}
    for _, declaration in parseTypes(source) do
        types[declaration.name] = declaration
    end
    local parsed = { requires = requires, types = types }
    cache[path] = parsed
    return parsed
end

-- The body of a declaration, through the aliases to the types of other files.
local function resolve(path: string, declaration: ApiTypes.Declaration): ApiTypes.Declaration
    local at, current = path, declaration
    for _ = 1, ApiFormat.MAX_ALIASES do
        local module, name = string.match(current.body, "^([%w_]+)%.([%w_]+)$")
        if module == nil then
            module, name = string.match(current.body, "^([%w_]+)%.([%w_]+)<.*>$")
        end
        local file = if module ~= nil then parse(at).requires[module] else nil
        local target = if file ~= nil and name ~= nil then parse(file).types[name] else nil
        if file == nil or target == nil then
            break
        end
        at, current = file, { name = declaration.name, params = target.params, body = target.body }
    end
    return current
end

local function buildApi(): { string }
    local lines: { string } = {}
    local separator = ApiFormat.SEPARATOR
    for _, entry in listEntries() do
        local parsed = parse(entry.path)
        for _, declaration in parsed.types do
            local resolved = resolve(entry.path, declaration)
            local name = `{entry.name}.{declaration.name}`
            local fields = splitFields(resolved.body)
            if fields == nil then
                table.insert(lines, `type {name}{resolved.params}{separator}{resolved.body}`)
            else
                table.insert(lines, `type {name}{resolved.params}{separator}table`)
                for _, field in fields do
                    table.insert(lines, `member {name}.{field.name}{separator}{field.type}`)
                end
            end
        end
        for _, returned in returnedKeys(fs.readFile(entry.path)) do
            local name = `{entry.name}.{returned.key}`
            table.insert(lines, `value {name}{separator}{normalizeType(returned.value)}`)
            -- A value that is a table of its own (`serializers`, `plugin`): its keys are public too.
            local file = parsed.requires[returned.value]
            local inners: { { key: string, value: string } } = {}
            if file ~= nil then
                inners = returnedKeys(fs.readFile(file))
            end
            for _, inner in inners do
                table.insert(lines, `value {name}.{inner.key}{separator}{normalizeType(inner.value)}`)
            end
        end
    end
    table.sort(lines)
    return lines
end

return buildApi
