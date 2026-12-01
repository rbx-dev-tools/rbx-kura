-- Recipes page: the data of a player erased at their request, or reset by an admin.
local PlayerData = require("../../../../src")

--- page
-- Yields. Call it from the tool or the webhook handler that receives the request.
local function erasePlayer(playerData: PlayerData.PlayerData, userId: number): string
    -- A player's slots and member records go first, while the profile still lists them.
    local loaded = playerData.loadAsync(userId, nil, "quiet")
    if loaded.ok then
        for _, listed in playerData.listRecords(userId) do
            local erased = playerData.eraseAsync(listed.id)
            if not erased.ok then
                return `Not erased: {erased.reason}, try again later.`
            end
        end
    end
    local erased = playerData.eraseAsync(userId)
    if not erased.ok then
        return `Not erased: {erased.reason}, try again later.` -- "Held": playing on another server
    end
    return "Erased."
end

local function resetPlayer(playerData: PlayerData.PlayerData, userId: number): string
    local reset = playerData.resetAsync(userId)
    return if reset.ok then `Reset (save: {reset.value}).` else `Not reset: {reset.reason}.`
end
--- end

return { erasePlayer = erasePlayer, resetPlayer = resetPlayer }
