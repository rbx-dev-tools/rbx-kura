-- Recipes page: a player's record restored to an earlier version by an admin.
local PlayerData = require("../../../../src")

--- page
-- Yields. The admin picks a time from the list, then restores the version current then.
local function listTimes(playerData: PlayerData.PlayerData, userId: number): { number }
    local listed = playerData.listVersionsAsync(userId)
    local times: { number } = {}
    if listed.ok then
        for _, version in listed.value do
            if not version.deleted then
                table.insert(times, version.createdMs) -- milliseconds since the Unix epoch
            end
        end
    end
    return times
end

local function restorePlayer(playerData: PlayerData.PlayerData, userId: number, atMs: number): string
    -- A restore replaces what the player plays with: the record must be free on every server.
    local restored = playerData.restoreAsync(userId, atMs)
    if restored.ok then
        return `Restored (save: {restored.value}).`
    elseif restored.reason == "Held" then
        return "Not restored: the player is playing, kick them first."
    end
    return `Not restored: {restored.reason}.` -- "Erased": the key holds nothing now
end
--- end

return { listTimes = listTimes, restorePlayer = restorePlayer }
