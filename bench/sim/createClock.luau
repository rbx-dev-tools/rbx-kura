-- The clocks of one server. `os.clock` only measures local durations and `os.time` differs from one
-- server to the next: both run at the server's own rate, and the wall clock carries an offset.
-- A frozen server's clocks keep running: they are the host's clocks, not the Luau scheduler's.
local SimFormat = require("./SimFormat")
local SimTypes = require("./SimTypes")

local function createClock(scheduler: SimTypes.Scheduler, options: SimTypes.ClockOptions?): SimTypes.Clock
    local offset = if options and options.offset then options.offset else 0
    local rate = 1 + (if options and options.drift then options.drift else 0)
    local uptime = if options and options.uptime then options.uptime else SimFormat.DEFAULT_UPTIME_SECONDS

    return {
        clock = function(): number
            return uptime + scheduler.now() * rate
        end,
        time = function(): number
            return math.floor(SimFormat.EPOCH_SECONDS + offset + scheduler.now() * rate)
        end,
        trueSeconds = function(localSeconds: number): number
            return localSeconds / rate
        end,
        setOffset = function(seconds: number)
            offset = seconds
        end,
        jump = function(seconds: number)
            offset += seconds
        end,
    }
end

return createClock
