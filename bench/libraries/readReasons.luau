-- The literals of the union `Reason`, read from the source that declares it.
local fs = require("@lune/fs")

local function readReasons(): { string }
    local source = string.gsub(fs.readFile("src/ResultTypes.luau"), "\r\n", "\n")
    local block = string.match(source, "export type Reason =\n(.-)\n\n") or ""
    local found: { string } = {}
    for _, line in string.split(block, "\n") do
        local code = string.match(line, "^(.-)%-%-") or line
        for reason in string.gmatch(code, '"(%a+)"') do
            table.insert(found, reason)
        end
    end
    return found
end

return readReasons
