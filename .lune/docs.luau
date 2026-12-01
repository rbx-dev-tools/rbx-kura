-- Writes the examples of the user documentation into their pages: `lune run docs`. The code of a
-- page is edited in its fixture (`bench/examples/docs`), which is analysed and run, never in the
-- page. Exits with 1 when a page has a block with no example or names one that does not exist;
-- the spec `docsPages` fails on the same and on a page that was not written again.
local DocsFormat = require("../bench/examples/docs/DocsFormat")
local fs = require("@lune/fs")
local process = require("@lune/process")
local readExample = require("../bench/examples/docs/readExample")
local stdio = require("@lune/stdio")
local syncPage = require("../bench/examples/docs/syncPage")

local failed = false
for _, path in DocsFormat.PAGES do
    local page = fs.readFile(path)
    local synced = syncPage(page, readExample)
    for _, problem in synced.problems do
        stdio.write(`{path}: {problem}\n`)
        failed = true
    end
    if synced.text ~= page then
        fs.writeFile(path, synced.text)
        stdio.write(`{path}: written\n`)
    end
end
if failed then
    process.exit(1)
end
