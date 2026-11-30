-- Constants of the invariant checker.

-- The game events through which value leaves a profile.
local OUTFLOWS: { [string]: boolean } = {
    gift = true,
    trade = true,
    drop = true,
    depositItem = true,
    depositCoins = true,
}
-- The requirement a refused load answers to, by the reason the load was refused with.
local REFUSALS: { [string]: string } = {
    MigrationFailed = "S2",
    NewerData = "S3",
    Corrupt = "I4",
}
-- The operations of the test game that bring coins into a record, for the audit.
local SOURCES: { [string]: boolean } = {
    earn = true,
    grantPurchase = true,
    giftCredit = true,
}

return table.freeze({
    OUTFLOWS = OUTFLOWS,
    REFUSALS = REFUSALS,
    SOURCES = SOURCES,
    -- How long after a switch was turned off its channel may still let value through (X1). The
    -- design polls the switches every 30 seconds; the bench allows twice that.
    SWITCH_BOUND_SECONDS = 60,
    -- How long a bug that creates value may go unseen by the audit (I3): a day.
    AUDIT_DELAY_SECONDS = 86400,
    -- The most the renewals of a full server may take of the write budget of the experience
    -- (E10): the share the library states, `SessionFormat.RENEW_BUDGET_SHARE`.
    RENEW_BUDGET_SHARE = 0.35,
})
