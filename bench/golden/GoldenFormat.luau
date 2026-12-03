-- Constants of the golden records (requirement A35).
return table.freeze({
    -- This version's records, which `lune run golden -- --write` writes and `lune run release`
    -- copies to `bench/golden/v<version>/`.
    RECORDS = "bench/golden/records",
    ROOT = "bench/golden",
    STORE_NAME = "golden",
    PLAYER = 1234567890,
    WORLD = "plot-17",
    -- How long a load may wait for a record a crashed server left held: past its lease.
    WAIT_SECONDS = 120,
})
