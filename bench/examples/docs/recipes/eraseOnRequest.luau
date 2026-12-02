-- Recipes page: the data of a player erased at their request, or reset by an admin.
local Kura = require("../../../../src")

--- page
-- Yields. Call it from the tool or the webhook handler that receives the request.
local function erasePlayer(store: Kura.Store, userId: number): string
    -- A player's slots and member records go first, while the profile still lists them.
    local loaded = store.loadAsync(userId, nil, "quiet")
    if loaded.ok then
        for _, listed in store.listRecords(userId) do
            local erased = store.eraseAsync(listed.id)
            if not erased.ok then
                return `Not erased: {erased.reason}, try again later.`
            end
        end
    end
    local erased = store.eraseAsync(userId)
    if not erased.ok then
        return `Not erased: {erased.reason}, try again later.` -- "Held": playing on another server
    end
    return "Erased."
end

local function resetPlayer(store: Kura.Store, userId: number): string
    local reset = store.resetAsync(userId)
    return if reset.ok then `Reset (save: {reset.value}).` else `Not reset: {reset.reason}.`
end
--- end

return { erasePlayer = erasePlayer, resetPlayer = resetPlayer }
