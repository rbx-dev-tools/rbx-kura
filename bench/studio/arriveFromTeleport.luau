-- What makes a server the arrival of the `teleport` scenario. The arrival place opens on its own
-- when Studio follows a teleport, with no runner to configure it: the first player who comes with
-- a run in the teleport data configures the game of that run, which loads the player, and starts
-- the phase `teleport/arrive`, whose verdict goes to the runner's sink. A plain join does nothing.
local StudioFormat = require("./StudioFormat")
local StudioTypes = require("./StudioTypes")
local readTeleportNote = require("./readTeleportNote")

local function arriveFromTeleport(engine: StudioTypes.Engine, harness: StudioTypes.Harness)
    local started = false
    engine.onJoined(function(_userId: number, data: unknown)
        local note = readTeleportNote(data)
        if note == nil or started then
            return
        end
        started = true
        harness.configure(note.studioRun, `http://{StudioFormat.SINK_HOST}:{StudioFormat.SINK_PORT}/`)
        harness.start("teleport", "arrive")
    end)
end

return arriveFromTeleport
