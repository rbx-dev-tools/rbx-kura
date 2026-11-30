-- Reads the two local clocks of this server at once (design 7.3).
local LibraryTypes = require("./LibraryTypes")

local function readStamp(clocks: LibraryTypes.Clocks): LibraryTypes.Stamp
    return { clock = clocks.clock(), time = clocks.time() }
end

return readStamp
