-- Troubleshooting page: renaming the key of a slice on purpose.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData)
    -- The slice was declared with `key = "setting"` before.
    local settings = playerData.slice({ key = "settings", default = { music = true } })
    -- Declared after the slices it writes. It runs on the records that hold "setting".
    playerData.recordMigration({
        name = "renameSettings",
        reads = { "setting" },
        writes = { "settings" },
        up = function(slices)
            return { settings = slices.setting }
        end,
    })
    return settings
end
