-- The durations of the protocol against the conditions they are chosen under (requirements E10
-- and section 8): the share of the write budget the renewals take, and the lease against the
-- takeover.
local DataStoreFormat = require("../../../bench/fakes/DataStoreFormat")
local SessionFormat = require("./SessionFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")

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

    spec.test("the margin before an announced restart leaves a release the time to give up", function(expect)
        expect.truthy(SessionFormat.RESTART_MARGIN_SECONDS > SessionFormat.RELEASE_GIVE_UP_SECONDS)
        expect.truthy(SessionFormat.RESTART_MARGIN_SECONDS > SessionFormat.CLOSE_BUDGET_SECONDS)
    end)
end
