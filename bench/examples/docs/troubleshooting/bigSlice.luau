-- Troubleshooting page: a slice that may grow.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData)
    return playerData.slice({
        key = "builds",
        default = { parts = {} :: { [string]: number } },
        maxBytes = 1000000, -- 262,144 by default; one key holds 4 MiB, all slices together
        writes = "clone", -- and clone along the path each operation changes
    })
end
