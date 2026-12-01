-- The file a `require("...")` names, from the file that makes it: a path that starts with a dot is
-- relative to the folder of that file, and `@self/` is the folder of an `init.luau`. Returns the
-- path of the file from the root of the repository, whether or not it exists (`<path>.luau`, or
-- `<path>/init.luau` when there is no such file), and nil for a require that is not relative: a
-- library of Lune.
local fs = require("@lune/fs")

local function resolveRequire(from: string, path: string): string?
    local folder = string.match(from, "^(.*)/[^/]+$") or "."
    local base: string
    if string.sub(path, 1, 6) == "@self/" then
        base = folder .. "/" .. string.sub(path, 7)
    elseif string.sub(path, 1, 1) == "." then
        base = folder .. "/" .. path
    else
        return nil
    end
    local parts: { string } = {}
    for _, part in string.split(base, "/") do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    local file = table.concat(parts, "/")
    return if fs.isFile(file .. ".luau") then file .. ".luau" else file .. "/init.luau"
end

return resolveRequire
