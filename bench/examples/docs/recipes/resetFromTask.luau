-- Support tools page: the script of an Open Cloud Luau Execution task.
-- The idea of a guide for support from a task: Scribe, `docgen/guides/open-cloud.md` (MIT).
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)
local declareCoins = require("./coins") -- shown: local declareCoins = require(game:GetService("ServerStorage").Data.coins)

--- page
-- Yields. The task makes the store as the game does: the same `storeName`, kinds and slices.
-- `services` is nil in a task.
local function resetFromTask(userId: number, services: Kura.Services?): string
    local store = Kura.createStore({ services = services, storeName = "docs" })
    declareCoins(store)
    -- Read first: a run before this one may have landed with its answer lost.
    local viewed = store.viewAsync(userId)
    if not viewed.ok then
        return `Not read: {viewed.reason}.`
    elseif not viewed.value.exists then
        return "No record."
    elseif viewed.value.held then
        return "Not reset: the player is playing, kick them and run again."
    end
    local reset = store.resetAsync(userId)
    return if reset.ok then `Reset (save: {reset.value}).` else `Not reset: {reset.reason}.`
end
--- end

return resetFromTask
