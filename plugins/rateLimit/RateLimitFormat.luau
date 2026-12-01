-- Defaults of the rate limit plugin (design 5.1, `IMMEDIATE_WRITES_PER_MINUTE`).
return table.freeze({
    PER_MINUTE = 6,
    BURST = 3,
})
