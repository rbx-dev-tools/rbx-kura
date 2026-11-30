-- The measures of the immutability study (docs/immutability.md). Run it from the repository root:
--
--   lune run immutability             the full pass (15 rounds), a minute or two
--   lune run immutability -- quick    3 rounds, to see that it runs
--
-- Prints the report and writes it to `bench-out/immutability/results.md`.
local ImmutFormat = require("../bench/immutability/ImmutFormat")
local fs = require("@lune/fs")
local process = require("@lune/process")
local runStudy = require("../bench/immutability/measure/runStudy")

local quick = table.find(process.args, "quick") ~= nil
local lines = runStudy(if quick then ImmutFormat.QUICK_ROUNDS else ImmutFormat.ROUNDS)
local text = table.concat(lines, "\n") .. "\n"
print(text)
fs.writeDir("bench-out/immutability")
fs.writeFile("bench-out/immutability/results.md", text)
