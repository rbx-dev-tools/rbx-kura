-- The graph a game loads (requirement A8): every file the main entry `init.luau` requires,
-- directly or not, read from the sources. The memory world and the rest of `testing/` stay out of
-- it; they are the entry `testing/init.luau` of their own, for the game's specs.
local SpecTypes = require("../bench/spec/SpecTypes")
local fs = require("@lune/fs")
local testing = require("./testing")

-- The file a require names, from the folder of the file that requires it; nil for a library of
-- Lune. `@self` is the folder of an `init.luau`.
local function resolve(from: string, path: string): string?
    local folder = string.match(from, "^(.*)/[^/]+$") or "."
    local base: string
    if string.sub(path, 1, 6) == "@self/" then
        base = folder .. "/" .. string.sub(path, 7)
    elseif string.sub(path, 1, 1) == "." then
        base = folder .. "/" .. path
    else
        return nil
    end
    local parts: { string } = {}
    for _, part in string.split(base, "/") do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    local file = table.concat(parts, "/")
    return if fs.isFile(file .. ".luau") then file .. ".luau" else file .. "/init.luau"
end

local function graphOf(entry: string): { [string]: boolean }
    local seen: { [string]: boolean } = {}
    local function visit(file: string)
        if seen[file] then
            return
        end
        seen[file] = true
        for path in string.gmatch(fs.readFile(file), 'require%("([^"]+)"%)') do
            local next = resolve(file, path)
            if next ~= nil then
                visit(next)
            end
        end
    end
    visit(entry)
    return seen
end

return function(spec: SpecTypes.Spec)
    spec.test("the main entry loads the core and none of testing/", function(expect)
        local graph = graphOf("src/init.luau")
        expect.truthy(graph["src/core/store/createPlayerData.luau"], "the core is read")
        for file in graph do
            expect.equal(string.find(file, "^src/testing/"), nil, `{file} is in a game's graph`)
        end
    end)

    spec.test("the entry testing/ gives checkDeclarations", function(expect)
        expect.truthy(graphOf("src/testing/init.luau")["src/testing/createMemoryWorld.luau"], "its memory world")
        expect.equal(type(testing.checkDeclarations), "function")
    end)
end
