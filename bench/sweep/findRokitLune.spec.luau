local SpecTypes = require("../spec/SpecTypes")
local findRokitLune = require("./findRokitLune")
local fs = require("@lune/fs")

-- A rokit folder of its own, in the bench's output folder, removed after.
local ROOT = "bench-out/spec-rokit"

return function(spec: SpecTypes.Spec)
    spec.test("finds the binary of the version the manifest names, not another", function(expect)
        local manifest = '[tools]\nlune = "lune-org/lune@0.10.4"\nstylua = "JohnnyMorganz/stylua@2.5.2"\n'
        local folder = `{ROOT}/tool-storage/lune-org/lune/0.10.4`
        fs.writeDir(folder)
        fs.writeFile(`{folder}/lune.exe`, "")
        fs.writeFile(`{folder}/lune`, "")
        local ok, problem = pcall(function()
            expect.equal(findRokitLune(ROOT, manifest, true), `{folder}/lune.exe`, "on Windows")
            expect.equal(findRokitLune(ROOT, manifest, false), `{folder}/lune`, "elsewhere")
            expect.equal(findRokitLune(ROOT, 'lune = "lune-org/lune@0.11.0"', false), nil, "another version")
            expect.equal(findRokitLune(ROOT, "[tools]\n", false), nil, "no lune in the manifest")
        end)
        fs.removeDir(ROOT)
        if not ok then
            error(problem, 0)
        end
    end)
end
