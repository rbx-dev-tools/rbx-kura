-- The durations of the protocol against the conditions they are chosen under (requirements E10
-- and section 8): the share of the write budget the renewals take, and the lease against the
-- takeover.
local DataStoreFormat = require("../../../bench/fakes/DataStoreFormat")
local SessionFormat = require("./SessionFormat")
local SessionTypes = require("./SessionTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local sessionTimes = require("./sessionTimes")
local takeoverDue = require("./takeoverDue")

return function(spec: SpecTypes.Spec)
    spec.test("the renewals of a player stay under the stated share of the writes that player brings", function(expect)
        -- The jitter shortens a period by up to RENEW_JITTER, by half of it on average.
        local period = SessionFormat.RENEW_PERIOD_SECONDS * (1 - SessionFormat.RENEW_JITTER / 2)
        local renewalsPerMinute = 60 / period
        local broughtPerMinute = DataStoreFormat.LIMITS.experienceWritePerPlayer
        expect.truthy(
            renewalsPerMinute <= SessionFormat.RENEW_BUDGET_SHARE * broughtPerMinute,
            `{renewalsPerMinute} renewals a minute for {broughtPerMinute} writes a player brings`
        )
    end)

    spec.test("a holder stops by itself before a taker may take its record", function(expect)
        local movesClose = SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS
        local takeover = SessionFormat.LEASE_SECONDS + SessionFormat.TAKEOVER_MARGIN_SECONDS
        expect.truthy(movesClose < takeover)
        expect.truthy(SessionFormat.RENEW_PERIOD_SECONDS * 2 < movesClose, "two failed renewals fit in the lease")
    end)

    spec.test("the second save of an announced restart is asked for within one renewal period", function(expect)
        expect.truthy(SessionFormat.RESTART_SAVE_LEAD_SECONDS > 0)
        expect.truthy(SessionFormat.RESTART_SAVE_LEAD_SECONDS <= SessionFormat.RENEW_PERIOD_SECONDS)
    end)

    spec.test("every period of the allowed range keeps the order of the lease", function(expect)
        for _, period in { SessionFormat.RENEW_PERIOD_MIN_SECONDS, 20, 30, SessionFormat.RENEW_PERIOD_MAX_SECONDS } do
            local times = sessionTimes(period)
            local movesClose = times.lease - SessionFormat.MOVE_MARGIN_SECONDS
            expect.truthy(times.renew * 2 < movesClose, `two failed renewals fit in the lease at {period} s`)
            expect.truthy(
                times.stretch < movesClose,
                `a stretched save still lands before the exits close at {period} s`
            )
            expect.truthy(times.restartLead <= times.renew)
            -- A release that waits for a reserved slice: renewed at most a period ago, it waits at
            -- most a period, then has its write time, and lands before a taker may take.
            expect.truthy(
                times.renew + times.reservedWait + SessionFormat.RELEASE_WRITE_SECONDS
                    <= times.lease + SessionFormat.TAKEOVER_MARGIN_SECONDS,
                `a release that waited still lands within the lease at {period} s`
            )
            expect.truthy(
                times.loadTimeout > times.lease + SessionFormat.TAKEOVER_MARGIN_SECONDS + 30,
                `a load outlasts a takeover after BindToClose at {period} s`
            )
            expect.truthy(times.lease <= SessionFormat.LEASE_MAX_SECONDS)
            expect.truthy(times.loadTimeout <= SessionFormat.LOAD_TIMEOUT_MAX_SECONDS)
        end
        local default = sessionTimes(SessionFormat.RENEW_PERIOD_SECONDS)
        expect.equal(default.lease, SessionFormat.LEASE_SECONDS)
        expect.equal(default.stretch, SessionFormat.RENEW_STRETCH_SECONDS)
        expect.equal(default.loadTimeout, SessionFormat.LOAD_TIMEOUT_SECONDS)
    end)

    spec.test("a release keeps time for its write, and a shutdown still lets it wait", function(expect)
        expect.truthy(SessionFormat.RELEASE_WRITE_SECONDS < SessionFormat.RELEASE_GIVE_UP_SECONDS)
        local afterPlugins = SessionFormat.CLOSE_BUDGET_SECONDS - SessionFormat.PLUGIN_CLOSE_SECONDS
        expect.truthy(
            afterPlugins - SessionFormat.RELEASE_WRITE_SECONDS >= SessionFormat.RENEW_PERIOD_SECONDS,
            "a release the shutdown starts after the plug-ins can wait a whole default period"
        )
    end)

    spec.test("the shortest period allowed keeps the renewals under their share", function(expect)
        local period = SessionFormat.RENEW_PERIOD_MIN_SECONDS * (1 - SessionFormat.RENEW_JITTER / 2)
        expect.truthy(60 / period <= SessionFormat.RENEW_BUDGET_SHARE * DataStoreFormat.LIMITS.experienceWritePerPlayer)
    end)

    spec.test("a taker waits the longer of its own lease and the holder's", function(expect)
        local now = 1000
        local clocks = {
            clock = function(): number
                return now
            end,
            time = function(): number
                return now
            end,
        }
        local function observation(lease: number?): SessionTypes.Observation
            return {
                holder = { sessionId = "job-1:1", epoch = 2, renewCount = 4, lease = lease },
                since = { clock = 1000, time = 1000 },
            }
        end
        local margin = SessionFormat.TAKEOVER_MARGIN_SECONDS
        now = 1000 + 30 + margin
        expect.truthy(takeoverDue(observation(nil), clocks, 30), "no stored lease: the taker's own")
        expect.truthy(takeoverDue(observation(20), clocks, 30), "a shorter stored lease changes nothing")
        expect.equal(takeoverDue(observation(60), clocks, 30), false, "a holder with a longer lease is not taken early")
        now = 1000 + 60 + margin
        expect.truthy(takeoverDue(observation(60), clocks, 30))
        expect.equal(
            takeoverDue(observation(1e9), clocks, 30),
            false,
            "a stored lease counts up to the longest allowed"
        )
        now = 1000 + SessionFormat.LEASE_MAX_SECONDS + margin
        expect.truthy(takeoverDue(observation(1e9), clocks, 30))
    end)
end
