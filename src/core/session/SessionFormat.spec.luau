-- The durations of the protocol against the conditions they are chosen under (requirements E10
-- and section 8): the share of the write budget the renewals take, and the lease against the
-- takeover.
local DataStoreFormat = require("../../../bench/fakes/DataStoreFormat")
local InvariantFormat = require("../../../bench/invariants/InvariantFormat")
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
        expect.equal(
            InvariantFormat.RENEW_BUDGET_SHARE,
            SessionFormat.RENEW_BUDGET_SHARE,
            "the bench judges the same share"
        )
    end)

    spec.test("a holder stops by itself before a taker may take its record", function(expect)
        local movesClose = SessionFormat.LEASE_SECONDS - SessionFormat.MOVE_MARGIN_SECONDS
        local takeover = SessionFormat.LEASE_SECONDS + SessionFormat.TAKEOVER_MARGIN_SECONDS
        expect.truthy(movesClose < takeover)
        expect.truthy(SessionFormat.RENEW_PERIOD_SECONDS * 2 < movesClose, "two failed renewals fit in the lease")
    end)
end
