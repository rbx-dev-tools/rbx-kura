-- Saves and releases a session in one write, and tries again until it lands or the time is up
-- (design 7.2, 7.7). This is what the lane runs for a release. A release that cannot land within
-- `RELEASE_GIVE_UP_SECONDS`, or within what a shutdown has left, is abandoned: the session ends,
-- the lock stays in the key with the last saved state, and the lease ends by itself.
--
-- The first try waits a few seconds for a slice a plug-in reserves and a collector feeds
-- (`awaitCollectable`): the save that releases is the last call of the collectors.
--
-- These two bounds are no safety rule, so they count on `os.clock` alone: a wall clock that
-- steps must not cut a release short. Every wait and every call is cut to the time left, so a
-- release in flight is over by the time the shutdown stops waiting for it (E4).
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local awaitCollectable = require("./awaitCollectable")
local endSession = require("./endSession")
local nextBackoff = require("../../libraries/nextBackoff")
local readStamp = require("../../libraries/readStamp")
local saveSession = require("./saveSession")

local function releaseSession(context: SessionTypes.Context, session: SessionTypes.Session): SessionTypes.SaveOutcome
    local services = context.services
    local clocks = services.clocks
    local started = session.releaseStart or readStamp(clocks)

    local function left(): number
        local seconds = SessionFormat.RELEASE_GIVE_UP_SECONDS - (clocks.clock() - started.clock)
        local closeStart = context.closeStart
        if closeStart ~= nil then
            seconds = math.min(seconds, SessionFormat.CLOSE_BUDGET_SECONDS - (clocks.clock() - closeStart.clock))
        end
        return seconds
    end

    if not session.finalCollected then
        -- Before the first try only: later tries collect what this one had to skip.
        awaitCollectable(context, session, left)
    end
    local attempt = 0
    while session.state ~= "Ended" do
        local seconds = left()
        if seconds <= 0 then
            endSession(context, session, "Unknown", "Unknown")
            break
        end
        local outcome = saveSession(context, session, "release", math.min(SessionFormat.CALL_TIMEOUT_SECONDS, seconds))
        if outcome == "Saved" or outcome == "NotOwned" then
            return outcome
        end
        attempt += 1
        local pause = nextBackoff(
            SessionFormat.SAVE_RETRY_SECONDS,
            SessionFormat.RENEW_PERIOD_SECONDS,
            attempt,
            SessionFormat.SAVE_RETRY_JITTER,
            services.random.next()
        )
        services.tasks.wait(math.max(math.min(pause, left()), 0))
    end
    return session.endOutcome
end

return releaseSession
