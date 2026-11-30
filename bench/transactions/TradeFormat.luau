-- Constants of the transaction scenarios.
return table.freeze({
    -- The store of the decision keys, beside the stores of the stand-in.
    DECISION_STORE = "standin.tx",
    -- Bringing a run to rest: rounds of "a fresh server loads every record, sweeps, releases".
    REST_ROUNDS = 4,
    RELEASE_SECONDS = 40,
    LOAD_SECONDS = 130,
    SETTLE_SECONDS = 400,
    -- How long a naive coordinator keeps trying a save that does not land.
    NAIVE_SAVE_TRIES = 5,
})
