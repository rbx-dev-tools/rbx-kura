-- Recipes page: the data of a player erased at their request, or reset by an admin.
local Kura = require("../../../../src")

--- page
-- Yields. Call it from the tool or the webhook handler that receives the request.
local function erasePlayer(store: Kura.Store, userId: number): string
    -- The profile lists the player's slots and member records, which go first: erasing it without
    -- having read that list would leave them behind for ever.
    local taken: Kura.Session? = nil
    if store.sessionOf(userId) == nil then
        local loaded = store.loadAsync(userId, nil, "quiet")
        if loaded.ok then
            taken = loaded.value
        elseif loaded.reason ~= "Erased" then
            return `Not erased: the profile did not load ({loaded.reason}), so nothing was erased.`
        end
        -- "Erased": an earlier run stopped on the profile, which it erases after every other record.
    end
    for _, listed in store.listRecords(userId) do
        local erased = store.eraseAsync(listed.id)
        if not erased.ok then
            if taken ~= nil then
                store.releaseAsync(taken) -- the player is not kept waiting for this tool
            end
            return `Not erased: {erased.reason}, try again later.`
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
