-- The packages of the workspace (docs/installation.md): each module reaches the core and the other
-- modules only through the link files of its declared dependencies, the core reaches no module,
-- and the link files of the repository are the ones `lune run links` writes.
local PackageFormat = require("./PackageFormat")
local SpecTypes = require("../spec/SpecTypes")
local expectedLinks = require("./expectedLinks")
local fs = require("@lune/fs")
local listMembers = require("./listMembers")
local listSources = require("../libraries/listSources")
local resolveRequire = require("../libraries/resolveRequire")

-- Every relative require of a source file, comments left out.
local function requiresOf(file: string): { string }
    local found = {}
    for _, line in string.split(fs.readFile(file), "\n") do
        local code = string.match(line, "^(.-)%-%-") or line
        for path in string.gmatch(code, 'require%("([^"]+)"%)') do
            table.insert(found, path)
        end
    end
    return found
end

local function startsWith(text: string, prefix: string): boolean
    return string.sub(text, 1, #prefix) == prefix
end

return function(spec: SpecTypes.Spec)
    spec.test("the link files are the ones lune run links writes, and no other", function(expect)
        local members = listMembers(".")
        local expected: { [string]: string } = {}
        for _, link in expectedLinks(".", members) do
            expected[link.path] = link.text
            local current = if fs.isFile(link.path) then fs.readFile(link.path) else nil
            expect.equal(current, link.text, `{link.path} is out of date: run lune run links`)
        end
        for _, member in members do
            local folder = `{member.folder}/{PackageFormat.LINKS}`
            if fs.isDir(folder) then
                for _, name in fs.readDir(folder) do
                    local path = `{folder}/{name}`
                    expect.truthy(expected[path] ~= nil or name == ".pesde", `{path} is no declared dependency`)
                end
            end
        end
    end)

    spec.test("a module requires its own files and its declared dependencies, nothing else", function(expect)
        local checked = 0
        for _, member in listMembers(".") do
            if member.folder == PackageFormat.CORE then
                continue
            end
            local declared: { [string]: boolean } = {}
            for _, dependency in member.manifest.dependencies do
                declared[`{member.folder}/{PackageFormat.LINKS}/{dependency.alias}.luau`] = true
            end
            for _, file in listSources(member.folder) do
                if startsWith(file, `{member.folder}/{PackageFormat.LINKS}/`) then
                    continue
                end
                checked += 1
                for _, path in requiresOf(file) do
                    local target = resolveRequire(file, path)
                    if target == nil then
                        expect.truthy(false, `{file} requires {path}, which is no file of the package`)
                    elseif startsWith(target, `{member.folder}/{PackageFormat.LINKS}/`) then
                        expect.truthy(declared[target], `{file} requires {path}, which its pesde.toml does not declare`)
                    else
                        expect.truthy(
                            startsWith(target, `{member.folder}/`),
                            `{file} requires {path} outside its package`
                        )
                    end
                end
            end
        end
        expect.truthy(checked > 100, "the files of the modules are read")
    end)

    spec.test("the core requires no module and nothing outside its folder", function(expect)
        for _, file in listSources(PackageFormat.CORE) do
            for _, path in requiresOf(file) do
                local target = resolveRequire(file, path)
                if target ~= nil then
                    expect.truthy(
                        startsWith(target, `{PackageFormat.CORE}/`),
                        `{file} requires {path} outside the core`
                    )
                end
            end
        end
    end)

    spec.test("each member declares the core it is built on, and every member is in the workspace", function(expect)
        local root = fs.readFile(PackageFormat.MANIFEST)
        expect.truthy(string.find(root, 'workspace_members = ["src", "modules/*"]', 1, true) ~= nil, "the members")
        for _, member in listMembers(".") do
            expect.truthy(fs.isFile(`{member.folder}/pesde.lock`), `{member.folder} has its lockfile`)
            if member.folder ~= PackageFormat.CORE then
                local onCore = false
                for _, dependency in member.manifest.dependencies do
                    onCore = onCore or (dependency.alias == "Kura" and dependency.workspace == "kura/kura")
                end
                expect.truthy(onCore, `{member.folder} depends on the core as Kura`)
                expect.equal(member.manifest.lib, "init.luau", member.folder)
            end
        end
    end)
end
