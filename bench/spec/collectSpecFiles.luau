-- Adds to `into` the path of every `<name>.spec.luau` under `directory`, in a stable order, skipping
-- the folders named `SpecFormat.SKIPPED_FOLDER` below it (the folder given is never skipped).
local SpecFormat = require("./SpecFormat")
local fs = require("@lune/fs")

local function collectSpecFiles(directory: string, into: { string })
    local entries = fs.readDir(directory)
    table.sort(entries)
    for _, entry in entries do
        local path = `{directory}/{entry}`
        if fs.isDir(path) then
            if entry ~= SpecFormat.SKIPPED_FOLDER then
                collectSpecFiles(path, into)
            end
        elseif string.sub(entry, -10) == ".spec.luau" then
            table.insert(into, path)
        end
    end
end

return collectSpecFiles
