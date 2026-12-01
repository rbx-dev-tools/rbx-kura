-- Waits until the game saw the release of every id, up to `seconds`. Returns whether it did.
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local findEvent = require("./findEvent")
local waitUntil = require("../libraries/waitUntil")

local function waitForReleases(stage: StudioTypes.Stage, ids: { number }, seconds: number): boolean
    local services = stage.game.services
    return waitUntil(services.tasks.wait, services.clocks.clock, seconds, StudioFormat.POLL_SECONDS, function(): boolean
        for _, id in ids do
            if findEvent(stage.game.events, "released", id) == nil then
                return false
            end
        end
        return true
    end)
end

return waitForReleases
