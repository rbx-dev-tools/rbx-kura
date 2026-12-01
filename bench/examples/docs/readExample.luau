-- What one example of the user documentation shows, by its name "<group>/<name>"; nil when there
-- is no such fixture or it shows nothing.
local DocsFormat = require("./DocsFormat")
local fs = require("@lune/fs")
local shownSource = require("./shownSource")

local function readExample(name: string): string?
    local path = `{DocsFormat.FOLDER}/{name}.luau`
    return if fs.isFile(path) then shownSource(fs.readFile(path)) else nil
end

return readExample
