-- Adds to `into` the path of every `<name>.spec.luau` under `directory`, in a stable order, skipping
-- the folder whose path is `SpecFormat.SKIPPED_PATH` below it (the folder given is never skipped,
-- so `--root bench/spec/fixtures` runs the fixtures).
local SpecFormat = require("./SpecFormat")
local fs = require("@lune/fs")

local function collectSpecFiles(directory: string, into: { string })
    local entries = fs.readDir(directory)
    table.sort(entries)
    for _, entry in entries do
        local path = `{directory}/{entry}`
        if fs.isDir(path) then
            if path ~= SpecFormat.SKIPPED_PATH then
                collectSpecFiles(path, into)
            end
        elseif string.sub(entry, -10) == ".spec.luau" then
            table.insert(into, path)
        end
    end
end

return collectSpecFiles
