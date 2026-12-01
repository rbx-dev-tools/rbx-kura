-- The files a run of the whole suite collects: the runner's own fixtures are left out by their
-- path, and nothing else is, whatever its folder is named.
local SpecFormat = require("./SpecFormat")
local SpecTypes = require("./SpecTypes")
local collectSpecFiles = require("./collectSpecFiles")
local fs = require("@lune/fs")
local traceProblem = require("../../src/libraries/traceProblem")

-- A tree of its own, in the bench's output folder, removed after.
local ROOT = "bench-out/spec-collect"

local function startsWith(text: string, prefix: string): boolean
    return string.sub(text, 1, #prefix) == prefix
end

return function(spec: SpecTypes.Spec)
    spec.test("a run of bench leaves out the runner's fixtures, and only them", function(expect)
        local collected: { string } = {}
        collectSpecFiles("bench", collected)
        local fixtures, runner = 0, 0
        for _, path in collected do
            if startsWith(path, SpecFormat.SKIPPED_PATH .. "/") then
                fixtures += 1
            elseif path == "bench/spec/collectSpecFiles.spec.luau" then
                runner += 1
            end
        end
        expect.equal(fixtures, 0, "fixtures collected")
        expect.equal(runner, 1, "this spec collected")
    end)

    spec.test("the folder given is collected even when it is the skipped one", function(expect)
        local collected: { string } = {}
        collectSpecFiles(SpecFormat.SKIPPED_PATH, collected)
        expect.truthy(table.find(collected, `{SpecFormat.SKIPPED_PATH}/raisesOutsideTest.spec.luau`), "a fixture")
    end)

    spec.test("a folder elsewhere named fixtures is collected", function(expect)
        fs.writeDir(`{ROOT}/module/fixtures`)
        fs.writeFile(`{ROOT}/module/fixtures/inner.spec.luau`, "")
        fs.writeFile(`{ROOT}/module/outer.spec.luau`, "")
        local collected: { string } = {}
        local problem: string? = nil
        local ok = xpcall(collectSpecFiles, function(raised: unknown)
            problem = traceProblem(raised)
        end, ROOT, collected)
        fs.removeDir(ROOT)
        if not ok then
            error(problem, 0)
        end
        expect.equal(collected, { `{ROOT}/module/fixtures/inner.spec.luau`, `{ROOT}/module/outer.spec.luau` })
    end)
end
