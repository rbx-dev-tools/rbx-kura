-- The program a sweep starts its workers with: the one given (`--lune`), else the `LUNE`
-- environment variable, else the Lune binary rokit installed for this repository (never its
-- shim, `findRokitLune`), else `lune` on the path. Lune does not tell a script where its own
-- executable is.
local findRokitLune = require("./findRokitLune")
local fs = require("@lune/fs")
local process = require("@lune/process")

local function luneProgram(given: string?): string
    if given ~= nil then
        return given
    end
    if process.env.LUNE ~= nil then
        return process.env.LUNE
    end
    local home = process.env.HOME or process.env.USERPROFILE
    local root = process.env.ROKIT_ROOT or (if home then `{home}/.rokit` else nil)
    if root ~= nil and fs.isFile("rokit.toml") then
        local found = findRokitLune(root, fs.readFile("rokit.toml"), process.os == "windows")
        if found ~= nil then
            return found
        end
    end
    return "lune"
end

return luneProgram
