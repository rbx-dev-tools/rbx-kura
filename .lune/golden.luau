-- The golden records of this version (requirement A35, CONTRIBUTING.md "The public API"):
-- `lune run golden -- --write` plays the golden cases (`bench/golden/writeGolden`) and writes one
-- JSON file per case to `bench/golden/records/`; `lune run golden` loads every golden file, this
-- version's and each release's (`bench/golden/v<version>/`), and exits with 1 on a problem.
local GoldenFormat = require("../bench/golden/GoldenFormat")
local checkGolden = require("../bench/golden/checkGolden")
local fs = require("@lune/fs")
local listGolden = require("../bench/golden/listGolden")
local process = require("@lune/process")
local serde = require("@lune/serde")
local writeGolden = require("../bench/golden/writeGolden")

if table.find(process.args, "--write") ~= nil then
    if not fs.isDir(GoldenFormat.RECORDS) then
        fs.writeDir(GoldenFormat.RECORDS)
    end
    for _, case in writeGolden() do
        fs.writeFile(`{GoldenFormat.RECORDS}/{case.name}.json`, serde.encode("json", case, true) .. "\n")
        print(`{GoldenFormat.RECORDS}/{case.name}.json written`)
    end
    process.exit(0)
end
local count, problems = 0, 0
for _, case in listGolden() do
    count += 1
    for _, problem in checkGolden(case) do
        problems += 1
        print(problem)
    end
end
print(`{count} golden cases, {problems} problems`)
process.exit(if problems == 0 then 0 else 1)
