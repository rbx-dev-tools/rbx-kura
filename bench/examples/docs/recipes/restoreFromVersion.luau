-- Recipes page: a player's record restored to an earlier version by an admin.
local Kura = require("../../../../src")

--- page
-- Yields. The admin picks a time from the list, then restores the version current then.
local function listTimes(store: Kura.Store, userId: number): { number }
    local listed = store.listVersionsAsync(userId)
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

local function restorePlayer(store: Kura.Store, userId: number, atMs: number): string
    -- A restore replaces what the player plays with: the record must be free on every server.
    local restored = store.restoreAsync(userId, atMs)
    if restored.ok then
        return `Restored (save: {restored.value}).`
    elseif restored.reason == "Held" then
        return "Not restored: the player is playing, kick them first."
    end
    return `Not restored: {restored.reason}.` -- "Erased": the key holds nothing now
end
--- end

return { listTimes = listTimes, restorePlayer = restorePlayer }
