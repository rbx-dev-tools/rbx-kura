-- The place of the suites on the real service holds every module their task scripts load, and a
-- place that lacks one is told before any run.
local CloudFormat = require("./CloudFormat")
local SpecTypes = require("../spec/SpecTypes")
local checkPlaceRequires = require("./checkPlaceRequires")
local fs = require("@lune/fs")
local hasText = require("../libraries/hasText")
local readPlaceMounts = require("./readPlaceMounts")

type Mount = { instance: string, path: string }

-- The project of the place as it was when the fakes first took a type from `bench/sim`: that
-- folder is not mounted.
local WITHOUT_SIM = [[{
  "name": "conformance",
  "globIgnorePaths": ["**/*.spec.luau"],
  "tree": {
    "$className": "DataModel",
    "ServerStorage": {
      "bench": {
        "$className": "Folder",
        "conformance": { "$path": "bench/conformance" },
        "fakes": { "$path": "bench/fakes" },
        "realcore": { "$path": "bench/realcore" },
        "spec": { "$path": "bench/spec" }
      },
      "modules": { "$path": "modules" },
      "src": { "$path": "src" }
    }
  }
}]]

return function(spec: SpecTypes.Spec)
    spec.test("the project is read as the instances it mounts and the files it leaves out", function(expect)
        local place = readPlaceMounts(WITHOUT_SIM)
        table.sort(place.mounts, function(a: Mount, b: Mount): boolean
            return a.instance < b.instance
        end)
        expect.equal(place.mounts[1], { instance = "ServerStorage.bench.conformance", path = "bench/conformance" })
        expect.equal(place.mounts[5], { instance = "ServerStorage.modules", path = "modules" })
        expect.equal(place.mounts[6], { instance = "ServerStorage.src", path = "src" })
        expect.equal(place.ignoredSuffixes, { ".spec.luau" })
        expect.fails(function()
            readPlaceMounts("not a project")
        end)
    end)

    spec.test("the place holds every module the task of each suite loads", function(expect)
        local project = fs.readFile(CloudFormat.PROJECT)
        for _, task in { CloudFormat.TASK_SOURCE, CloudFormat.CORE_TASK_SOURCE } do
            expect.equal(checkPlaceRequires(project, fs.readFile(task)), {}, task)
        end
    end)

    spec.test("a place that lacks a folder of the graph is told, with the file that requires it", function(expect)
        local problems = checkPlaceRequires(WITHOUT_SIM, fs.readFile(CloudFormat.TASK_SOURCE))
        expect.equal(#problems, 1, table.concat(problems, "; "))
        expect.truthy(hasText(problems[1], "bench/sim/SimTypes.luau is in no $path of the project"), problems[1])
        expect.truthy(hasText(problems[1], "required by bench/fakes/DataStoreTypes.luau"), problems[1])
    end)

    spec.test("an entry the project does not hold, a missing file and a library of Lune are told", function(expect)
        local task = table.concat({
            "local a = require(ServerStorage.elsewhere.module)",
            "local b = require(ServerStorage.bench.spec.SpecFormat)",
            "local c = require(ServerStorage.bench.fakes.noSuchFile)",
        }, "\n")
        local problems = table.concat(checkPlaceRequires(WITHOUT_SIM, task), "; ")
        expect.truthy(hasText(problems, "ServerStorage.elsewhere.module, which no $path"), problems)
        expect.truthy(hasText(problems, "ServerStorage.bench.fakes.noSuchFile, which names no file"), problems)
        expect.equal(hasText(problems, "SpecFormat"), false, "an entry the place holds is no problem")
        -- The zstd of the fakes is Lune's: mounted, it would still not load on a server.
        local lune = "local d = require(ServerStorage.bench.fakes.compressZstd)"
        local told = table.concat(checkPlaceRequires(WITHOUT_SIM, lune), "; ")
        expect.truthy(hasText(told, 'requires "@lune/serde", which a Roblox server does not have'), told)
    end)
end
