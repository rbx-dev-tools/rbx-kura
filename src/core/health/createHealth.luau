-- The health of the data stores as one instance sees them (requirement A32, design 32.3): every
-- data store call the core makes is told here with what became of it, counted by the second over
-- the last `WINDOW_SECONDS`, and judged with the budget (`judgeHealth`). `changed` hears every
-- move of the state, once.
--
-- An incident leaves the window on its own: a timer set for the second the oldest one leaves
-- judges again, so a server whose calls all stopped (an outage stops the saves too) still goes
-- back to "Healthy" once two minutes pass without an incident.
local HealthFormat = require("./HealthFormat")
local HealthTypes = require("./HealthTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local judgeHealth = require("./judgeHealth")

type Health = PlayerDataTypes.Health

local function createHealth(
    clock: () -> number,
    delay: LibraryTypes.Delay,
    held: () -> boolean,
    changed: (health: Health) -> ()
): HealthTypes.Monitor
    -- By the second the call answered in.
    local calls: { [number]: number } = {}
    local incidents: { [number]: number } = {}
    local current: Health = "Healthy"
    local cancelTimer: (() -> ())? = nil

    -- Drops the seconds that left the window, and answers what is left and the oldest incident.
    local function count(buckets: { [number]: number }, oldest: number): (number, number?)
        local total, first = 0, nil
        for second, amount in buckets do
            if second <= oldest then
                buckets[second] = nil
            else
                total += amount
                if first == nil or second < first then
                    first = second
                end
            end
        end
        return total, first
    end

    local judge: () -> Health
    judge = function(): Health
        local now = clock()
        local oldest = now - HealthFormat.WINDOW_SECONDS
        local answered = count(calls, oldest)
        local failed, first = count(incidents, oldest)
        local health: Health = judgeHealth({ calls = answered, incidents = failed, held = held() })
        if cancelTimer ~= nil then
            cancelTimer()
            cancelTimer = nil
        end
        if first ~= nil then
            -- The second the oldest incident leaves the window, and a hair after it.
            cancelTimer = delay(first + HealthFormat.WINDOW_SECONDS - now + 1, function()
                cancelTimer = nil
                judge()
            end)
        end
        if health ~= current then
            current = health
            changed(health)
        end
        return health
    end

    return {
        called = function(call: HealthTypes.Call)
            local second = math.floor(clock())
            calls[second] = (calls[second] or 0) + 1
            if call == "failed" or call == "throttled" or call == "timeout" then
                incidents[second] = (incidents[second] or 0) + 1
            elseif call ~= "answered" then
                exhaustiveMatch(call)
            end
            judge()
        end,
        state = judge,
    }
end

return createHealth
