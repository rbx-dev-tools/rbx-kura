-- The snapshot of the public API (CONTRIBUTING.md, "The public API"): `lune run api` exits with 1
-- when the code differs from `bench/api/kura.api.txt` and prints the lines that differ;
-- `lune run api -- --write` writes the file from the code. A change of the public API is a change
-- of that file, seen in the diff of the pull request.
local ApiFormat = require("../bench/api/ApiFormat")
local buildApi = require("../bench/api/buildApi")
local fs = require("@lune/fs")
local process = require("@lune/process")
local renderApi = require("../bench/api/renderApi")

local text = renderApi(buildApi())
if table.find(process.args, "--write") ~= nil then
    fs.writeFile(ApiFormat.SNAPSHOT, text)
    print(`{ApiFormat.SNAPSHOT} written`)
    process.exit(0)
end
local written = if fs.isFile(ApiFormat.SNAPSHOT) then fs.readFile(ApiFormat.SNAPSHOT) else ""
if written == text then
    print("the public API is the snapshot")
    process.exit(0)
end
local now: { [string]: boolean } = {}
for _, line in string.split(text, "\n") do
    now[line] = true
end
local before: { [string]: boolean } = {}
for _, line in string.split(written, "\n") do
    before[line] = true
    if not now[line] and line ~= "" then
        print(`- {line}`)
    end
end
for line in now do
    if not before[line] and line ~= "" then
        print(`+ {line}`)
    end
end
print("the public API differs from the snapshot: run lune run api -- --write and review the diff")
process.exit(1)
