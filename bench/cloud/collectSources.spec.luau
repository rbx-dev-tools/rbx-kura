local ImmutFormat = require("../immutability/ImmutFormat")
local SpecTypes = require("../spec/SpecTypes")
local collectSources = require("./collectSources")
local fs = require("@lune/fs")
local immutPlaceFiles = require("./immutPlaceFiles")
local immutTaskScript = require("./immutTaskScript")

local function reader(files: { [string]: string }): (path: string) -> string
    return function(path: string): string
        return files[path] or error(`no file {path}`, 0)
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("relative requires are followed from file to file; comments are not", function(expect)
        local files = {
            ["a/main.luau"] = '-- require("./ghost")\nlocal b = require("./b")\nlocal c = require("../lib/c")\r\n',
            ["a/b.luau"] = 'local c = require("../lib/c")',
            ["lib/c.luau"] = "return 1",
        }
        expect.equal(collectSources({ "a/main.luau" }, reader(files)), { "a/b.luau", "a/main.luau", "lib/c.luau" })
    end)

    spec.test("a require a Roblox server cannot run raises", function(expect)
        local files = { ["main.luau"] = 'local fs = require("@lune/fs")' }
        expect.fails(function()
            collectSources({ "main.luau" }, reader(files))
        end, "a Lune module")
    end)

    spec.test("the study's entries reach the Luau table case and nothing of Lune", function(expect)
        local paths = collectSources(ImmutFormat.ENGINE_ENTRIES, fs.readFile)
        expect.truthy(table.find(paths, "bench/conformance/cases/luauTableSemantics.luau"), "the case")
        expect.truthy(table.find(paths, "src/libraries/deepFreeze.luau"), "the library's freeze")
        for _, path in paths do
            expect.truthy(string.find(path, ".spec.luau", 1, true) == nil, `{path} is not a spec`)
        end
    end)

    spec.test("the place holds each source twice, the native copy differing by its first line", function(expect)
        local files = immutPlaceFiles({ "x/y.luau" }, reader({ ["x/y.luau"] = "return 1\n" }))
        expect.equal(files["plain/x/y.luau"], "return 1\n")
        expect.equal(files["native/x/y.luau"], "--!native\nreturn 1\n")
        expect.truthy(
            string.find(files["immutability.project.json"], '"native": { "$path": "native" }', 1, true),
            "project"
        )
    end)

    spec.test("a task's options come first, as a local the source reads", function(expect)
        expect.equal(
            immutTaskScript("return OPTIONS", { task = 2, rounds = 21, deadline = 230 }),
            "local OPTIONS = { task = 2, rounds = 21, deadline = 230 }\nreturn OPTIONS"
        )
    end)
end
