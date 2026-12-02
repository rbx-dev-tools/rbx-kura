-- What one example of the user documentation shows, by its name "<group>/<name>", or
-- "<group>/<name>.<piece>" for one piece of it; nil when there is no such fixture or piece, or it
-- shows nothing.
local DocsFormat = require("./DocsFormat")
local fs = require("@lune/fs")
local shownSource = require("./shownSource")

local function readExample(name: string): string?
    local file, piece = string.match(name, "^([^.]+)%.(.+)$")
    local path = `{DocsFormat.FOLDER}/{file or name}.luau`
    return if fs.isFile(path) then shownSource(fs.readFile(path), piece) else nil
end

return readExample
