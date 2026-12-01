-- Files in memory for the specs of the snapshot test (design 30.8): the `SnapshotFiles` a game
-- hands in, over a table of paths, so a spec reads and changes what the test kept. `list` gives
-- the names of the files directly under a folder, sorted.
local TestingTypes = require("../../src/testing/TestingTypes")

local function createMemoryFiles(): TestingTypes.MemoryFiles
    local contents: { [string]: string } = {}
    local files: TestingTypes.SnapshotFiles = {
        read = function(path: string): string?
            return contents[path]
        end,
        write = function(path: string, text: string)
            contents[path] = text
        end,
        list = function(folder: string): { string }
            local names: { string } = {}
            local prefix = folder .. "/"
            for path in contents do
                local rest = if string.sub(path, 1, #prefix) == prefix then string.sub(path, #prefix + 1) else nil
                if rest ~= nil and string.find(rest, "/", 1, true) == nil then
                    table.insert(names, rest)
                end
            end
            table.sort(names)
            return names
        end,
    }
    return { files = files, contents = contents }
end

return createMemoryFiles
