-- Roblox's RunService for one server: the frame signals and the environment questions.
-- The frame loop only runs once something listens, and stops with the server.
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")
local createSignal = require("./createSignal")

-- The table is read by untyped library code, so it is `any` at this boundary.
local function createRunService(
    scheduler: SimTypes.Scheduler,
    server: string,
    clock: SimTypes.Clock,
    start: (target: (...any) -> (), ...any) -> ()
): { [string]: any }
    local heartbeat = createSignal(start)
    local beating = false
    local connect = heartbeat.Connect

    function heartbeat.Connect(self: WorldTypes.EngineSignal, listener: (...any) -> ())
        if not beating then
            beating = true
            scheduler.spawn(server, function()
                while true do
                    local slept = scheduler.sleep(clock.trueSeconds(SimFormat.FRAME_SECONDS))
                    heartbeat:Fire(slept / clock.trueSeconds(1))
                end
            end)
        end
        return connect(self, listener)
    end

    return {
        Heartbeat = heartbeat,
        PostSimulation = heartbeat,
        Stepped = heartbeat,
        IsStudio = function(): boolean
            return false
        end,
        IsServer = function(): boolean
            return true
        end,
        IsClient = function(): boolean
            return false
        end,
        IsRunning = function(): boolean
            return true
        end,
    }
end

return createRunService
