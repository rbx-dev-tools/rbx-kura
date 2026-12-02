-- Recipes page: a teleport through the library, so the destination finds the record saved and
-- free. `TeleportService` and `player` are `any` here: the standard platform the analysis runs on
-- knows no Roblox type.
local PlayerData = require("../../../../src")

return function(playerData: PlayerData.PlayerData, TeleportService: any, player: any, placeId: number): boolean
    --- page
    local result = playerData.teleportAsync(player.UserId, function()
        TeleportService:TeleportAsync(placeId, { player })
    end, function()
        return player.Parent == nil -- the player left meanwhile
    end)
    if not result.ok then
        -- "SaveFailed", "SaveUnknown", "SendFailed"...: the player stays, with a session here
        print("teleport refused:", result.reason)
    end
    --- end
    return result.ok
end
