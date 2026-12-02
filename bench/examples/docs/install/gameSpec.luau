-- Installation page: a game's Lune spec requires the core from its `roblox_packages` folder and
-- loads the testing entry on demand.
local KuraEntry = require("../../../../src")

return function()
    --- page
    local Kura = KuraEntry -- shown: local Kura = require("../roblox_packages/Kura")
    local Testing = Kura.loadTesting()
    local world = Testing.createMemoryWorld()
    --- end
    return world
end
