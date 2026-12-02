-- The figures of the Studio storage fallback (requirement A18, design 29.2).

return table.freeze({
    -- Texts of an error that say Studio has no access to the data stores, found anywhere in the
    -- message of the probe's read. Any other error (a throttle code, an outage, a timeout) keeps
    -- Roblox's data stores: in Studio an outage is still an outage (P5).
    NO_ACCESS = table.freeze({
        -- Measured (requirements section 0, 2026-12-01): a read with Studio API access off, as
        -- `502: API Services rejected request with error. Error code: 7 Reason: Studio access to
        -- APIs is not allowed.`
        table.freeze({ text = "Studio access to APIs is not allowed", cause = "Studio API access is off" }),
        -- Measured the same day: the text of a write with the same setting off. The probe reads,
        -- so it is only met when a port answers a read with it.
        table.freeze({
            text = "if API access is not enabled",
            cause = "Studio API access is off",
        }),
        -- Not measured (section 0): the wording documented for a place that was never published.
        -- `DataStoreService` raises it from `GetDataStore` itself, which the probe calls.
        table.freeze({ text = "publish this place", cause = "the place is not published" }),
    }),
    -- What a game does about such a refusal, said once by `createNoAccessCheck`.
    NO_ACCESS_FIX = "Turn on Game Settings > Security > Enable Studio Access to API Services"
        .. " (a place never published must be published first).",
    -- How long the probe waits for its read, in seconds: the time any call of the core is given
    -- (`SessionFormat.CALL_TIMEOUT_SECONDS`). A read with no answer keeps Roblox's data stores.
    PROBE_TIMEOUT_SECONDS = 20,
    -- The key the probe reads in the main store of the instance: a key no record has (a record is
    -- `u<userId>` or `w<id>`), so the read costs nothing but itself.
    PROBE_KEY = "kura-probe",
})
