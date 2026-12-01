-- Waits until `count` players are in the server and the game loaded each of them, leaving out the
-- ids in `besides`. Returns those ids, sorted, or nil on timeout.
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local findEvent = require("./findEvent")
local waitUntil = require("../libraries/waitUntil")

local function waitForPlayers(stage: StudioTypes.Stage, count: number, besides: { number }?): { number }?
    local services = stage.game.services
    local skipped: { number } = besides or {}
    local found: { number } = {}
    local held = waitUntil(
        services.tasks.wait,
        services.clocks.clock,
        StudioFormat.LOAD_SECONDS,
        StudioFormat.POLL_SECONDS,
        function(): boolean
            found = {}
            for _, id in stage.engine.playerIds() do
                if table.find(skipped, id) == nil and findEvent(stage.game.events, "loaded", id) ~= nil then
                    table.insert(found, id)
                end
            end
            return #found >= count
        end
    )
    if not held then
        return nil
    end
    table.sort(found)
    return found
end

return waitForPlayers
