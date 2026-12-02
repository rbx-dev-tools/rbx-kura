-- Recipes page: settings a player changes on any server, in an instance of the `unlocked` mode.

--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

type Settings = { music: number, language: string }

return function(services: PlayerData.Services)
    -- A second instance beside the game's, for data with no value: no owner and no lease, so a
    -- player who changes server never waits for it. Its own `game` prefix: an unlocked instance
    -- never takes a record of the session mode.
    local settingsData = PlayerData.createPlayerData({
        services = services,
        game = "mysettings",
        dataVersion = 1,
        mode = "unlocked",
    })
    local settings = settingsData.slice<<Settings>>({
        key = "settings",
        default = { music = 0.5, language = "en" },
    })

    -- Never yields. The last server to save a change of this slice wins.
    local function setMusic(userId: number, volume: number): PlayerData.Reason?
        local changed = settings.update(userId, function(data)
            return { music = math.clamp(volume, 0, 1), language = data.language }
        end)
        return if changed.ok then nil else changed.reason
    end

    return { playerData = settingsData, settings = settings, setMusic = setMusic }
end
