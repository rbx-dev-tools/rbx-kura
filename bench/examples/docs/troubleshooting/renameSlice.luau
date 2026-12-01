-- Troubleshooting page: renaming the key of a slice on purpose.
local PlayerData = require("../../../../src")

--- page
return function(playerData: PlayerData.PlayerData)
    -- The slice was declared with `key = "setting"` before: it is now retired.
    playerData.retiredSlice({ key = "setting" })
    -- The first step of the new slice moves the old data in, on every record that holds it.
    return playerData.slice({
        key = "settings",
        default = { music = true },
        migrations = {
            {
                reads = { setting = "retired" },
                move = function(_, sources)
                    return sources.setting
                end,
            },
        },
    })
end
